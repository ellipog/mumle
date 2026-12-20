# mumle

Dictation for Hyprland on Linux. Press a hotkey, speak, and the text is typed into the focused window. When nothing is focused, it shows in a card with Copy and Dismiss.

A small local model cleans up the transcript (filler words, self-corrections, punctuation), and a word bank fixes words the speech-to-text model gets wrong.

You bring the models: any speech-to-text server with an OpenAI-style transcription API or whisper.cpp's `/inference`, and any chat completions server (llama.cpp, Ollama, LM Studio) for the cleanup.

Not built yet.

## License

MIT
