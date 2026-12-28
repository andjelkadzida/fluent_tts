// Linux implementation of fluent_tts, built on Speech Dispatcher.
//
// The plugin handles one utterance at a time; the queue lives in Dart.
// Speech Dispatcher reports progress on its own thread; those reports are
// moved to the GLib main loop before they touch any state.

#include "include/fluent_tts/fluent_tts_plugin.h"

#include "sentence_breaks.h"

#include <flutter_linux/flutter_linux.h>
#include <libspeechd.h>
#include <sys/socket.h>

#include <cerrno>
#include <climits>
#include <csignal>
#include <cmath>
#include <cstring>
#include <memory>
#include <string>
#include <vector>

#define FLUENT_TTS_PLUGIN(obj)                                     \
  (G_TYPE_CHECK_INSTANCE_CAST((obj), fluent_tts_plugin_get_type(), \
                              FluentTtsPlugin))

namespace {

// Whether there is a connection and the Speech Dispatcher daemon is still at
// the other end; it can crash or be restarted at any time. No notification
// arrives then for the message that was being spoken, and any further call
// on the connection may wait for a reply forever, so this is checked first.
//
// The client library marks a lost connection by clearing one of these fields,
// depending on its version, but 0.12.0-rc2 (in Ubuntu 24.04) does not notice
// at all. So the socket is asked too: it has "nothing yet" when all is well,
// and reads as ended when the daemon is gone.
bool IsConnected(const SPDConnection* connection) {
  if (connection == nullptr || connection->socket < 0 ||
      connection->stream == nullptr) {
    return false;
  }
  char byte;
  const ssize_t got =
      recv(connection->socket, &byte, 1, MSG_PEEK | MSG_DONTWAIT);
  return got > 0 ||
         (got < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR));
}

// The utterance being spoken.
struct Job {
  std::string id;
  std::string text;
  std::string voice_id;
  std::string language;
  double rate = 1.0;
  double pitch = 1.0;
  double volume = 1.0;
  bool started = false;
  // Byte offsets in `text` where its sentences start. Each sentence is sent
  // as its own message, so that a pause can stop speech and resume can
  // repeat the sentence it stopped in.
  std::vector<size_t> sentences;
  size_t sentence = 0;
  // Speech Dispatcher id of the message being spoken; notifications carrying
  // any other id belong to something that was already stopped.
  int message_id = -1;
  // How often Speech Dispatcher was connected to again for this utterance.
  int reconnects = 0;
};

// Everything the plugin knows, in one C++ object so that GObject only has
// to manage a single pointer.
struct State {
  SPDConnection* connection = nullptr;
  std::unique_ptr<Job> current;
  bool paused = false;
  bool listening = false;

  // What the connection is currently set to. Every setting is a round trip
  // to the Speech Dispatcher daemon, so it is only sent when it changes.
  std::string applied_voice;
  int applied_rate = INT_MIN;
  int applied_pitch = INT_MIN;
  int applied_volume = INT_MIN;
  SPDVoiceType default_voice_type = SPD_MALE1;
  std::string default_language;

  // Timer that looks after the connection while something is spoken; 0 when
  // it is not running.
  guint watch = 0;

  ~State() {
    if (watch != 0) g_source_remove(watch);
    if (IsConnected(connection)) spd_cancel(connection);
    if (connection != nullptr) spd_close(connection);
  }
};

const int kMaxReconnects = 2;

struct Notice {
  size_t message_id;
  SPDNotificationType type;
};

// Speech Dispatcher's speed scale runs from -100 to 100 and is defined by
// the output module. The default module (espeak-ng, with its default
// configuration) maps it linearly onto words per minute: 80 at -100, 170 at
// 0 and 449 at 100. These constants invert that, so a multiplier of 2.0 is
// twice the words per minute. The fastest it can go is 449/170, about 2.6x.
const double kNormalWpm = 170.0;
const double kMinWpm = 80.0;
const double kMaxWpm = 449.0;

double SpeechdRate(double multiplier) {
  const double wpm = kNormalWpm * multiplier;
  if (wpm >= kNormalWpm) {
    return 100.0 * (wpm - kNormalWpm) / (kMaxWpm - kNormalWpm);
  }
  return -100.0 * (kNormalWpm - wpm) / (kNormalWpm - kMinWpm);
}

int Clamp100(double value) {
  if (value < -100.0) return -100;
  if (value > 100.0) return 100;
  return static_cast<int>(std::lround(value));
}

using fluent_tts_sentences::SentenceStarts;

std::string StringArg(FlValue* args, const char* key) {
  FlValue* value = fl_value_lookup_string(args, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_STRING) {
    return std::string();
  }
  return fl_value_get_string(value);
}

double NumberArg(FlValue* args, const char* key, double fallback) {
  FlValue* value = fl_value_lookup_string(args, key);
  if (value == nullptr) return fallback;
  if (fl_value_get_type(value) == FL_VALUE_TYPE_FLOAT) {
    return fl_value_get_float(value);
  }
  if (fl_value_get_type(value) == FL_VALUE_TYPE_INT) {
    return static_cast<double>(fl_value_get_int(value));
  }
  return fallback;
}

}  // namespace

struct _FluentTtsPlugin {
  GObject parent_instance;

  FlMethodChannel* methods;
  FlEventChannel* events;
  State* state;
};

G_DEFINE_TYPE(FluentTtsPlugin, fluent_tts_plugin, g_object_get_type())

// The process has one Speech Dispatcher connection, owned by one plugin
// instance. Its callbacks carry no user data, so that instance is kept here.
// Only read and written on the main thread.
static FluentTtsPlugin* g_plugin = nullptr;

static void emit(FluentTtsPlugin* self, const char* type, const std::string& id,
                 const char* message = nullptr, const char* code = nullptr) {
  if (!self->state->listening || self->events == nullptr) return;
  g_autoptr(FlValue) event = fl_value_new_map();
  fl_value_set_string_take(event, "type", fl_value_new_string(type));
  fl_value_set_string_take(event, "id", fl_value_new_string(id.c_str()));
  if (message != nullptr) {
    fl_value_set_string_take(event, "message", fl_value_new_string(message));
  }
  if (code != nullptr) {
    fl_value_set_string_take(event, "code", fl_value_new_string(code));
  }
  fl_event_channel_send(self->events, event, nullptr, nullptr);
}

// Ends the current utterance with `type`.
static void finish(FluentTtsPlugin* self, const char* type,
                   const char* message = nullptr, const char* code = nullptr) {
  State* state = self->state;
  if (!state->current) return;
  const std::string id = state->current->id;
  state->current.reset();
  state->paused = false;
  emit(self, type, id, message, code);
}

// Stops the utterance in progress, which reports "cancel".
static void stop(FluentTtsPlugin* self) {
  State* state = self->state;
  if (!state->current) return;
  // Its own cancel notification is stale from here on.
  state->current->message_id = -1;
  if (IsConnected(state->connection)) spd_cancel(state->connection);
  finish(self, "cancel");
}

static void on_speechd_event(size_t message_id, size_t client_id,
                             SPDNotificationType type);

static void drop_connection(State* state) {
  if (state->connection == nullptr) return;
  spd_close(state->connection);
  state->connection = nullptr;
  // A new connection starts out with the daemon's own settings.
  state->applied_voice.clear();
  state->applied_rate = INT_MIN;
  state->applied_pitch = INT_MIN;
  state->applied_volume = INT_MIN;
}

static bool ensure_connection(State* state) {
  if (IsConnected(state->connection)) return true;
  drop_connection(state);
  // Writing to a daemon that has just gone away must fail, not end the app.
  // GLib does the same as soon as an app uses a socket of its own.
  struct sigaction pipe_action;
  if (sigaction(SIGPIPE, nullptr, &pipe_action) == 0 &&
      pipe_action.sa_handler == SIG_DFL) {
    signal(SIGPIPE, SIG_IGN);
  }
  SPDConnection* connection =
      spd_open("fluent_tts", "main", nullptr, SPD_MODE_THREADED);
  if (connection == nullptr) return false;
  connection->callback_begin = on_speechd_event;
  connection->callback_end = on_speechd_event;
  connection->callback_cancel = on_speechd_event;
  spd_set_notification_on(connection, SPD_BEGIN);
  spd_set_notification_on(connection, SPD_END);
  spd_set_notification_on(connection, SPD_CANCEL);
  // What the user's configuration selects, to go back to after other choices.
  const SPDVoiceType voice_type = spd_get_voice_type(connection);
  state->default_voice_type = voice_type > 0 ? voice_type : SPD_MALE1;
  char* language = spd_get_language(connection);
  state->default_language = language != nullptr ? language : "";
  free(language);
  state->connection = connection;
  return true;
}

// Sends the settings of `job` that differ from what the connection has.
static void apply_settings(State* state, const Job& job) {
  SPDConnection* connection = state->connection;
  // Speech Dispatcher keeps what it was last told. A picked voice stays
  // selected even after a change of language, and would read French with a
  // German voice; choosing a voice type again is what lets it go. An utterance
  // that names neither gets back the language the connection started with.
  std::string key;
  if (!job.voice_id.empty()) {
    key = "v:" + job.voice_id;
  } else if (!job.language.empty()) {
    key = "l:" + job.language;
  }
  if (key != state->applied_voice) {
    if (!job.voice_id.empty()) {
      spd_set_synthesis_voice(connection, job.voice_id.c_str());
    } else {
      if (state->applied_voice.rfind("v:", 0) == 0) {
        spd_set_voice_type(connection, state->default_voice_type);
      }
      const std::string& language =
          job.language.empty() ? state->default_language : job.language;
      if (!language.empty()) {
        spd_set_language(connection, language.c_str());
      }
    }
    state->applied_voice = key;
  }
  // Speech Dispatcher uses -100..100 with 0 as normal for all three.
  const int rate = Clamp100(SpeechdRate(job.rate));
  if (rate != state->applied_rate) {
    spd_set_voice_rate(connection, rate);
    state->applied_rate = rate;
  }
  const int pitch = Clamp100(100.0 * std::log2(job.pitch));
  if (pitch != state->applied_pitch) {
    spd_set_voice_pitch(connection, pitch);
    state->applied_pitch = pitch;
  }
  const int volume = Clamp100(-100.0 + 200.0 * job.volume);
  if (volume != state->applied_volume) {
    spd_set_volume(connection, volume);
    state->applied_volume = volume;
  }
}

static gboolean check_connection(gpointer user_data);

// Hands the current sentence to Speech Dispatcher. Returns its message id, or
// a negative number if it was not accepted.
static int send_sentence(State* state) {
  const Job& job = *state->current;
  const size_t begin = job.sentences[job.sentence];
  const size_t end = job.sentence + 1 < job.sentences.size()
                         ? job.sentences[job.sentence + 1]
                         : job.text.size();
  const std::string piece = job.text.substr(begin, end - begin);
  return spd_say(state->connection, SPD_MESSAGE, piece.c_str());
}

// Sends the current sentence of the current utterance, connecting to Speech
// Dispatcher again first if it has gone away.
static void say_sentence(FluentTtsPlugin* self) {
  State* state = self->state;
  Job& job = *state->current;
  int message_id = IsConnected(state->connection) ? send_sentence(state) : -1;
  while (message_id < 0 && !IsConnected(state->connection) &&
         job.reconnects < kMaxReconnects) {
    ++job.reconnects;
    if (!ensure_connection(state)) break;
    apply_settings(state, job);
    message_id = send_sentence(state);
  }
  if (message_id < 0) {
    if (!IsConnected(state->connection)) {
      finish(self, "error", "The connection to Speech Dispatcher was lost.",
             "engine_unavailable");
    } else {
      finish(self, "error", "Speech Dispatcher rejected the text.",
             "synthesis_failed");
    }
    return;
  }
  job.message_id = message_id;
  if (state->watch == 0) {
    state->watch = g_timeout_add_seconds(1, check_connection, self);
  }
}

// Runs every second while something is spoken. If Speech Dispatcher went away
// in the middle of a sentence, that sentence is spoken again.
static gboolean check_connection(gpointer user_data) {
  FluentTtsPlugin* self = FLUENT_TTS_PLUGIN(user_data);
  State* state = self->state;
  if (state->current && !state->paused && !IsConnected(state->connection)) {
    state->current->message_id = -1;
    say_sentence(self);
  }
  if (state->current && !state->paused) return G_SOURCE_CONTINUE;
  state->watch = 0;
  return G_SOURCE_REMOVE;
}

// Runs on the main loop for every Speech Dispatcher notification.
static gboolean handle_notice(gpointer data) {
  std::unique_ptr<Notice> notice(static_cast<Notice*>(data));
  FluentTtsPlugin* self = g_plugin;
  if (self == nullptr) return G_SOURCE_REMOVE;
  State* state = self->state;
  // Notifications for messages we already gave up on are ignored.
  if (!state->current ||
      static_cast<int>(notice->message_id) != state->current->message_id) {
    return G_SOURCE_REMOVE;
  }
  switch (notice->type) {
    case SPD_EVENT_BEGIN:
      if (!state->current->started) {
        state->current->started = true;
        emit(self, "start", state->current->id);
      }
      break;
    case SPD_EVENT_END:
      if (++state->current->sentence < state->current->sentences.size()) {
        say_sentence(self);
      } else {
        finish(self, "done");
      }
      break;
    case SPD_EVENT_CANCEL:
      finish(self, "cancel");
      break;
    default:
      break;
  }
  return G_SOURCE_REMOVE;
}

// Called by Speech Dispatcher on its own thread.
static void on_speechd_event(size_t message_id, size_t client_id,
                             SPDNotificationType type) {
  (void)client_id;
  g_idle_add(handle_notice, new Notice{message_id, type});
}

// Starts `job` now, replacing whatever is in progress.
static void speak(FluentTtsPlugin* self, std::unique_ptr<Job> job) {
  State* state = self->state;
  stop(self);
  state->current = std::move(job);
  state->current->sentences = SentenceStarts(state->current->text);
  apply_settings(state, *state->current);
  say_sentence(self);
}

static FlValue* list_voices(State* state) {
  FlValue* list = fl_value_new_list();
  SPDVoice** voices = spd_list_synthesis_voices(state->connection);
  if (voices == nullptr) return list;
  for (SPDVoice** it = voices; *it != nullptr; ++it) {
    SPDVoice* voice = *it;
    if (voice->name == nullptr) continue;
    g_autoptr(FlValue) map = fl_value_new_map();
    fl_value_set_string_take(map, "id", fl_value_new_string(voice->name));
    fl_value_set_string_take(map, "name", fl_value_new_string(voice->name));
    fl_value_set_string_take(
        map, "locale",
        fl_value_new_string(voice->language != nullptr ? voice->language : ""));
    fl_value_set_string_take(map, "quality", fl_value_new_string("standard"));
    fl_value_set_string_take(map, "gender", fl_value_new_string("unspecified"));
    fl_value_set_string_take(map, "requiresNetwork", fl_value_new_bool(FALSE));
    fl_value_append(list, map);
  }
  free_spd_voices(voices);
  return list;
}

static FlMethodResponse* success(FlValue* value = nullptr) {
  return FL_METHOD_RESPONSE(fl_method_success_response_new(value));
}

static FlMethodResponse* failure(const char* code, const char* message) {
  return FL_METHOD_RESPONSE(fl_method_error_response_new(code, message, nullptr));
}

static FlMethodResponse* no_engine() {
  return failure("engine_unavailable",
                 "Could not connect to Speech Dispatcher. Is the "
                 "speech-dispatcher package installed?");
}

static void method_call_cb(FlMethodChannel* channel, FlMethodCall* method_call,
                           gpointer user_data) {
  FluentTtsPlugin* self = FLUENT_TTS_PLUGIN(user_data);
  State* state = self->state;
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);
  const bool has_args =
      args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP;
  g_autoptr(FlMethodResponse) response = nullptr;
  std::unique_ptr<Job> to_speak;
  bool resume_speaking = false;

  if (strcmp(method, "speak") == 0) {
    auto job = std::make_unique<Job>();
    if (has_args) {
      job->id = StringArg(args, "id");
      job->text = StringArg(args, "text");
      job->voice_id = StringArg(args, "voiceId");
      job->language = StringArg(args, "language");
      job->rate = NumberArg(args, "rate", 1.0);
      job->pitch = NumberArg(args, "pitch", 1.0);
      job->volume = NumberArg(args, "volume", 1.0);
    }
    if (job->id.empty()) {
      response = failure("bad_arguments", "id and text are required.");
    } else if (!ensure_connection(state)) {
      response = no_engine();
    } else {
      response = success();
      to_speak = std::move(job);
    }
  } else if (strcmp(method, "stop") == 0) {
    stop(self);
    response = success();
  } else if (strcmp(method, "pause") == 0) {
    const bool ok = state->current && !state->paused;
    if (ok) {
      // spd_pause only takes effect at an index mark the synthesizer has not
      // passed yet. espeak-ng runs ahead of the audio, so a message often
      // ends anyway, and the connection stays paused and holds back every
      // later message. Stopping, and repeating the sentence on resume, does
      // not depend on the output module.
      state->paused = true;
      state->current->message_id = -1;
      if (IsConnected(state->connection)) spd_cancel(state->connection);
      emit(self, "pause", state->current->id);
    }
    g_autoptr(FlValue) value = fl_value_new_bool(ok);
    response = success(value);
  } else if (strcmp(method, "resume") == 0) {
    const bool ok = state->current && state->paused;
    if (ok) {
      state->paused = false;
      emit(self, "resume", state->current->id);
      resume_speaking = true;
    }
    g_autoptr(FlValue) value = fl_value_new_bool(ok);
    response = success(value);
  } else if (strcmp(method, "getVoices") == 0) {
    if (!ensure_connection(state)) {
      response = no_engine();
    } else {
      g_autoptr(FlValue) voices = list_voices(state);
      response = success(voices);
    }
  } else if (strcmp(method, "configureAudio") == 0 ||
             strcmp(method, "getOutputVolume") == 0) {
    // Nothing to configure or read: Linux has no silent switch, and the app
    // cannot see the system volume.
    response = success();
  } else if (strcmp(method, "synthesizeToFile") == 0) {
    response = failure("unsupported",
                       "Synthesis to a file is not available on Linux.");
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  // Answer first, so that events of the new utterance never overtake the
  // reply to the call that started it.
  fl_method_call_respond(method_call, response, nullptr);
  if (to_speak) speak(self, std::move(to_speak));
  if (resume_speaking) say_sentence(self);
}

static FlMethodErrorResponse* listen_cb(FlEventChannel* channel, FlValue* args,
                                        gpointer user_data) {
  FLUENT_TTS_PLUGIN(user_data)->state->listening = true;
  return nullptr;
}

static FlMethodErrorResponse* cancel_cb(FlEventChannel* channel, FlValue* args,
                                        gpointer user_data) {
  FLUENT_TTS_PLUGIN(user_data)->state->listening = false;
  return nullptr;
}

static void fluent_tts_plugin_dispose(GObject* object) {
  FluentTtsPlugin* self = FLUENT_TTS_PLUGIN(object);
  if (g_plugin == self) g_plugin = nullptr;
  delete self->state;  // closes the connection
  self->state = nullptr;
  g_clear_object(&self->methods);
  g_clear_object(&self->events);
  G_OBJECT_CLASS(fluent_tts_plugin_parent_class)->dispose(object);
}

static void fluent_tts_plugin_class_init(FluentTtsPluginClass* klass) {
  G_OBJECT_CLASS(klass)->dispose = fluent_tts_plugin_dispose;
}

static void fluent_tts_plugin_init(FluentTtsPlugin* self) {
  self->state = new State();
}

void fluent_tts_plugin_register_with_registrar(FlPluginRegistrar* registrar) {
  FluentTtsPlugin* plugin =
      FLUENT_TTS_PLUGIN(g_object_new(fluent_tts_plugin_get_type(), nullptr));
  g_plugin = plugin;

  FlBinaryMessenger* messenger = fl_plugin_registrar_get_messenger(registrar);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();

  plugin->methods =
      fl_method_channel_new(messenger, "fluent_tts/methods", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      plugin->methods, method_call_cb, g_object_ref(plugin), g_object_unref);

  plugin->events =
      fl_event_channel_new(messenger, "fluent_tts/events", FL_METHOD_CODEC(codec));
  fl_event_channel_set_stream_handlers(plugin->events, listen_cb, cancel_cb,
                                       g_object_ref(plugin), g_object_unref);

  g_object_unref(plugin);
}
