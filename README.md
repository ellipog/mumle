# mumle

Dictation for Hyprland on Linux. Press a hotkey, speak, and the text is typed into the focused text field. When no field has focus, it shows in a card with Copy and Dismiss.

A small local model cleans up the transcript (filler words, self-corrections, punctuation), and a word bank fixes words the speech-to-text model gets wrong.

You bring the models: any speech-to-text server with an OpenAI-style transcription API or whisper.cpp's `/inference`, and any chat completions server (llama.cpp, Ollama, LM Studio) for the cleanup. The example config runs Cohere Transcribe 2.0 through CrispASR for English, NB-Whisper large for Norwegian, and OpenWhispr's 4B text-edit model through llama.cpp for the cleanup. On an RTX 4090 a sentence is typed about 0.3 s after recording stops.

## Requirements

- Hyprland and PipeWire (`pw-record`)
- `wtype` and `wl-clipboard`
- [Calx](https://calxlang.com) to build it
- For the example config: an NVIDIA GPU with about 6 GB of free VRAM (8 GB with the Norwegian profile), `llama-cpp` and `ggml-cuda`, and about 6 GB of disk for the models
- For the pill and the card: the Omarchy shell

## Install

Build it:

```sh
calx build --release src/mumle.calx -o ~/.local/bin/mumle
```

Get CrispASR and the models the example config uses (the CrispASR releases page has builds for other GPUs):

```sh
sudo pacman -S --needed llama-cpp ggml-cuda wtype wl-clipboard
mkdir -p ~/.local/share/mumle/models
cd ~/.local/share/mumle
curl -L https://github.com/CrispStrobe/CrispASR/releases/download/v0.8.61/crispasr-linux-x86_64-cuda13.tar.gz | tar xz
mv crispasr-linux-x86_64-cuda13 crispasr
cd models
curl -LO https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF/resolve/main/cohere-transcribe-2-q8_0.gguf
curl -LO https://huggingface.co/OpenWhispr/openwhispr-text-edit-4b-GGUF/resolve/main/openwhispr-text-edit-4b-v1-Q4_K_M.gguf
# Only for the Norwegian profile:
curl -L -o nb-whisper-large-q5_0.bin https://huggingface.co/NbAiLab/nb-whisper-large/resolve/main/ggml-model-q5_0.bin
```

Copy the config and the word bank, and check them:

```sh
mkdir -p ~/.config/mumle
cp config.example.toml ~/.config/mumle/config.toml
cp words.example.txt ~/.config/mumle/words.txt
mumle check
```

Drop the `[profile.no.stt]` section if you don't want Norwegian; it starts a third server.

Add the pill, the card and the bar icon to the Omarchy shell:

```sh
cp -r plugin ~/.config/omarchy/plugins/elliot.mumle
omarchy plugin enable elliot.mumle
omarchy bar put elliot.mumle --section right
```

Make mumle Omarchy's dictation backend:

```sh
install -m755 omarchy/omarchy-dictation-mumle ~/.local/bin/
omarchy-dictation-use mumle
omarchy-restart-hyprctl
```

## Keys

As Omarchy's dictation backend, mumle gets Omarchy's dictation keys:

- Hold Right Alt to talk, and let go to type it. On layouts where Right Alt is AltGr, hold it alone for a moment first.
- Alt + Space starts recording, and pressing it again types it.

The first press starts the daemon. Each dictation starts the servers its profile uses, and they load while it records: on an RTX 4090 both models are ready within a second. A server no dictation has used for `idle_minutes` (3 by default) stops, to free the GPU. `idle_minutes = 0` keeps them running from the start. `mumle quit` stops it all.

[omarchy/shortcuts.lua](omarchy/shortcuts.lua) adds Alt + Shift + Space for Norwegian. Copy it to `~/.config/mumle/shortcuts.lua`, and Omarchy loads it while mumle is the backend.

Without Omarchy's dictation keys, bind the commands yourself, and start `mumle serve` at login.

### Right Alt for dictation only

The `mumle:ralt_dictation` XKB option makes Right Alt a dictation key and nothing else, and moves AltGr to Right Ctrl. Press Right Alt to start recording, and press it again to type it. Copy it to `~/.config/xkb` (add the rules to yours if you have some there):

```sh
mkdir -p ~/.config/xkb
cp -r omarchy/xkb/rules omarchy/xkb/symbols ~/.config/xkb/
```

Add it to `kb_options` in `~/.config/hypr/input.lua`, after Omarchy's own option:

```lua
hl.config({ input = { kb_options = "omarchy:shift_caps_compose,mumle:ralt_dictation" } })
```

Then uncomment the last three lines of `~/.config/mumle/shortcuts.lua`, and run `hyprctl reload`.

Let go of every key before the text arrives. Text typed while a modifier is still down can reach Hyprland as shortcuts.

### Enter to send

While a dictation runs, Enter stops it, and once the text is in, mumle presses Enter for you, which sends a chat message or runs a command. Enter goes back to the windows as soon as the dictation ends. `send_key` in the config picks another key, and `send_key = ""` leaves Enter alone.

## Text fields

With fcitx5 running, as it does on Omarchy, mumle asks it whether a text field has focus before typing. When the window has none, the text goes on the card instead of into the window as keys.

Windows in `paste_anywhere` put a paste into their message box when no field has focus, so mumle pastes there anyway, and presses the send key only once the paste has put a field in focus. T3 Code is on the list by default.

Windows that fcitx5 doesn't know get the text either way.

## Styles

Each app can have its own style for dictations. Click the microphone in the bar to pick one for each open app:

| Style | |
|---|---|
| Default | Cleaned up, with capitals and a period |
| Casual | All lowercase, no period at the end, and slang kept |
| Formal | Rewritten formally: "yeah I'm gonna" becomes "Yes, I will" |
| Verbatim | The transcript as heard, after the word bank, with no cleanup |
| Custom | Your own choice of lowercase, the period and cleanup, plus instructions |

mumle follows these instructions itself, after the cleanup, so they always hold:

- no apostrophes (`don't` becomes `dont`)
- no commas
- no punctuation (marks at the ends of words and sentences, so `5:30` and `llama.cpp` keep theirs)
- no period, or no full stop
- no caps, no capitals, no uppercase, or lowercase
- casual, which the cleanup is already

Each comma, period or "and" starts a new instruction, so `casual, no caps, no apostrophes` is three. When an app's instructions ask for anything else, as Formal does, the cleanup model rewrites the cleaned text by them in a second request, which takes 0.1 to 0.2 s more. It follows rewrites such as British spelling, a formal tone or "end every message with lol", but not rules about single characters, which is why mumle does those. A rewrite that fails the [cleanup checks](#cleanup-checks) isn't used, and `mumle last` says why in `style_because`.

The styles are kept in `~/.config/mumle/styles.json`, which the bar panel writes and the daemon reads at each dictation:

```json
{ "apps": { "discord": { "style": "casual" },
            "foot": { "style": "custom", "lowercase": true, "period": false,
                      "cleanup": true, "notes": "Shell commands." } } }
```

The keys under `apps` are Hyprland window classes (`hyprctl activewindow` shows them). `mumle clean --app discord "some text"` shows what an app's style makes of some text, `mumle last` shows which app and style the last dictation got, and `omarchy-shell shell toggle elliot.mumle` opens the panel, for binding to a key.

## Commands

| Command | |
|---|---|
| `mumle serve` | Runs the daemon, which records, runs the servers in the config while they are needed, and types |
| `mumle start [profile]` | Starts recording |
| `mumle stop` | Stops recording and types what was said |
| `mumle toggle [profile]` | Starts recording, or stops it and types |
| `mumle send` | Stops recording, and presses the send key once the text is in. The send key runs it |
| `mumle cancel` | Throws away the recording or the dictation in progress |
| `mumle last` | Prints the last dictation, with what was heard and how long each step took |
| `mumle copy` | Copies the last dictation |
| `mumle add-word WORD [HEARD]` | Adds a word to the word bank, or what it's heard as to one that's there |
| `mumle file PATH [--profile NAME]` | Transcribes and cleans up a WAV file, and prints the result |
| `mumle clean TEXT [--profile NAME] [--app CLASS]` | Runs the word bank and the cleanup on text, in the style of the app with window class CLASS if given, and prints the result |
| `mumle status` | Prints the daemon's state |
| `mumle watch` | Prints the daemon's events as JSON lines |
| `mumle check` | Reads the config and prints what it found |
| `mumle quit` | Stops the daemon and its servers |

To run with another config file, put it before the command: `mumle --config PATH serve`.

## Config

[config.example.toml](config.example.toml) lists every key with its default. The ones you're most likely to change:

- `mic`: the PipeWire source to record from. Empty uses the default.
- `output`: `type` types with wtype. `paste` puts the text on the clipboard, presses Ctrl+V (Ctrl+Shift+V in the `terminals`), and then puts back what the clipboard held. `card` always shows the card. Pasting is faster: a 260-character sentence takes about 30 ms to paste and about 1 s to type.
- `[stt]` and `[cleanup]`: the servers' URLs, and the `start` commands mumle runs when it starts. Leave `start` out to run a server yourself.

### Profiles

A profile is a `[profile.NAME]` section, picked with `mumle start NAME` or `mumle toggle NAME`. Its top-level keys fall back to the ones at the top of the file. Its own `[profile.NAME.stt]` or `[profile.NAME.cleanup]` replaces that section whole, so a Norwegian server doesn't pick up the English `language`.

### Word bank

`~/.config/mumle/words.txt` has one word per line, spelled the way it should be typed. After `=` come what the speech model writes instead, separated by commas:

```
Claude Code = cloud code, clod code
Hyprland = hyper land
llama.cpp
```

mumle swaps those before the cleanup model sees the text, and gives the cleanup model the whole list. With `send_words = true`, Whisper models get the list as their prompt too. `mumle last` shows what was heard, so you can see what to add.

### Cleanup checks

The cleanup model is told to fix the transcript and nothing else, at temperature 0. When its answer still can't be trusted, mumle types the transcript as heard (after the word bank) instead, and `mumle last` says why in `raw_because`. That happens when the answer:

- was cut off, or is empty
- is much longer or shorter than the transcript
- starts with a preamble such as "Here is" or "Sure"
- has the prompt's transcript tags in it
- changes a number, unless the speaker corrected themselves
- has a word from the word bank that wasn't said, or anything close to it
- didn't come within `cleanup.timeout_ms`, plus `timeout_ms_per_char` for each character heard

### Other models

For speech to text, any server with `/v1/audio/transcriptions` works with `api = "openai"`, and whisper.cpp's server with `api = "whisper-cpp"` and its `/inference` URL. For the cleanup, any chat completions endpoint works: llama.cpp, Ollama, LM Studio, or a hosted API with `api_key`. Set `model` for servers that serve several.

mumle waits for each server it starts until `health` answers 200, by default `/health` on the server's host and port. Ollama has no `/health`, so give it `health = "http://127.0.0.1:11434/"`.

`cleanup.options` is added to the request as it is. The default is for llama.cpp; set `options = {}` for servers that reject unknown fields.

## Files

- `~/.config/mumle/styles.json`: each app's style. See [Styles](#styles).
- `~/.local/state/mumle/history.jsonl`: every dictation, with what was heard. Set `history = false` to keep none.
- `~/.local/state/mumle/server-N.log`: each server's output, from the last time the daemon started.
- `~/.local/state/mumle/daemon.log`: the daemon's output, when the Omarchy key started it.

## License

MIT
