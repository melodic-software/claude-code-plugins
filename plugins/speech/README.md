# speech

Text-to-speech narration for Claude Code. `/speech:narrate` turns a script into `narration.wav`
plus `words.json`, which gives a start and end time for every word. A video, a caption track or an
interactive page can then follow the voice word by word.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install speech@melodic-software
```

## Skills

| Skill | What it does |
|---|---|
| `/speech:narrate <script>` | Writes `narration.wav` (24 kHz mono) and `words.json` (one `{word, start, end}` per script word) |
| `/speech:setup [check \| apply install-model]` | `check` is the read-only report from `scripts/check.py`: one PASS or FAIL row per prerequisite, each FAIL with its remedy; `apply install-model` downloads the pinned model files |

## The kokoro backend

kokoro is the default backend. It runs [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M)
(Apache-2.0) on your CPU through onnxruntime and sends nothing over the network while it speaks.
It uses the
[timestamped ONNX export](https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX-timestamped),
which reports how long each input token lasts, so the word timings come from the model itself.
`scripts/kokoro-assets.json` pins the revision and the sha256 of every file: the fp32 model,
its tokenizer, and the 28 English voices.

espeak-ng turns each word into the phonemes Kokoro reads. **espeak-ng is GPL-3.0, so you install
it; the plugin never installs, downloads or ships it.** The plugin also avoids the Python packages
that bundle it (`espeakng-loader`) or wrap it under the GPL (`phonemizer`): it runs your
`espeak-ng` command directly.

## The backend chain

`narrate.py --backend-chain openai,kokoro` tries the named backends in order and lets one of
them voice the whole script: `kokoro` (local, free), `openai` and `elevenlabs` (paid, only with
`--allow-paid-voice`) and `command` (your own command line, with `{script}` and `{out}`). Before
any of the online ones the script passes a secret and machine-data scan; a hit stops the run with
nothing sent. Retries, the timeout, exit codes and `voice.json` are in `narrate.py`'s docstring.
`edge-tts`, a free online backend that reviewer-media once tried first, was removed: it is licensed
LGPL-3.0-only and calls an undocumented Microsoft endpoint.

The `openai` backend voices with `gpt-realtime-2.1-mini` by default, through one
[Realtime API](https://developers.openai.com/api/docs/guides/realtime) WebSocket session per call
(the `aiohttp` package from `requirements.txt`), and fails the call unless the transcript of its
audio holds the script's words exactly. The `openai_model`, `openai_voice` and `openai_instructions`
options set the model, voice and tone; a `tts-1*` or `gpt-4o-mini-tts*` model still posts
`/v1/audio/speech` until those models shut down on 2027-01-06
([deprecations](https://developers.openai.com/api/docs/deprecations)).

- **Full invocation.** `narrate.py` runs through `pydeps.py`, and a paid backend exits 3 without
  `--allow-paid-voice`:

  ```bash
  python3 "${CLAUDE_PLUGIN_ROOT}/scripts/pydeps.py" run --data-dir "${CLAUDE_PLUGIN_DATA}" -- \
    "${CLAUDE_PLUGIN_ROOT}/scripts/narrate.py" --data-dir "${CLAUDE_PLUGIN_DATA}" \
    --script <script file> --out <output folder> --backend-chain openai,kokoro \
    --key-wrapper '${user_config.key_wrapper}' --allow-paid-voice
  ```

- **Measured vs. estimated word timings.** `kokoro` and `elevenlabs` write measured
  word timings (`"timing": "measured"` in `words.json`, preserving leading silence and pauses).
  `openai` and `command` estimate word timings by character length (`"timing": "estimated"`).
  Consumers that synchronize captions to exact word onsets should prefer a measured backend.

## The elevenlabs backend (optional, third-party)

`scripts/elevenlabs.py` sends the script text to the [ElevenLabs](https://elevenlabs.io) REST API at
`api.elevenlabs.io` and writes the same two files. It is off unless you ask for it by name. The
official ElevenLabs MCP server is archived, so the plugin calls the REST API directly with the Python
standard library.

- **Key and `key_wrapper`.** Set `ELEVENLABS_API_KEY` (or `OPENAI_API_KEY` for `openai`) in your
  shell environment, or configure the `key_wrapper` plugin option to inject the key into the child
  process at run time. `key_wrapper` runs directly as an argv list with no shell (resolved through
  `PATHEXT` on Windows, skipping extensionless POSIX shims): pass either a bare executable
  name/path with no spaces or a JSON argv array such as
  `["my-wrapper", "--env", "{env}={secret}", "--"]`. Shell command strings and shell metacharacters
  are rejected. The plugin never stores, prints or logs the key, never takes it as an argument, and
  sends it only in the request header. To verify key resolution without printing any value:

  ```bash
  python3 "${CLAUDE_PLUGIN_ROOT}/scripts/elevenlabs.py" --check-key --key-wrapper '${user_config.key_wrapper}'
  python3 "${CLAUDE_PLUGIN_ROOT}/scripts/narrate.py" --check-key openai --key-wrapper '${user_config.key_wrapper}'
  ```

- **Quota statement before every call.** The script prints the character count, the host, the model
  and voice, your plan's remaining character quota (from `GET /v1/user/subscription`) and a link to
  the pricing page, then stops. It states no prices. `--proceed` is required to send anything, and
  the skill passes it only after you agree.
- **Cache.** An identical request (text, voice, model, voice settings, output format) reuses the
  stored audio and timings from `<plugin data>/elevenlabs-cache/` with no call and no key. When no
  plugin data directory resolves, the cache is `$XDG_CACHE_HOME/claude-speech/elevenlabs` (default
  `~/.cache`). `--no-cache` makes a fresh call.
- **Retries.** HTTP 429 and 5xx are retried with jittered exponential backoff, honoring
  `Retry-After`; 401, 422 and other client errors fail at once with the API's error code and
  message. `words.json` records the call's `request-id` and `character-cost` headers.
- **Model.** The default is `eleven_v4`; the `elevenlabs_model` option changes it, and the script's
  `MODELS` table lists the models it accepts.
  [reference/elevenlabs.md](reference/elevenlabs.md) points at the live ElevenLabs docs.
- **Organization egress floor.** Managed settings can set `SPEECH_EGRESS_FLOOR=local` in `env`.
  Managed settings outrank every other settings layer, so a user cannot unset it. The backend then
  exits 4 with the reason, before it reads the key or prints the quota statement. An unrecognized value is
  treated as `local`; `any` or unset allows the backend.
- **Text to speech only.** No voice cloning, speech-to-text or other ElevenLabs endpoints.

Word times come from the API's per-character alignment: a word spans its first to its last character.

## Prerequisites

| Prerequisite | Installed by | Needed for |
|---|---|---|
| `ELEVENLABS_API_KEY` / `OPENAI_API_KEY` (optional) | you (environment or `key_wrapper`) | paid elevenlabs / openai backends only |
| Python 3.12 or later | you | the install hook and every script |
| Node.js | you | starting the SessionStart hook |
| espeak-ng | you (`apt`/`dnf`/`pacman`/`brew install espeak-ng`, `winget install eSpeak-NG.eSpeak-NG`) | `/speech:narrate` |
| numpy, onnxruntime | the SessionStart hook (`install_python_deps_enabled`, off by default) or the repair line | `/speech:narrate` |
| Kokoro model, tokenizer, voices (about 340 MB) | `/speech:setup apply install-model`, into the `model_dir` option's folder when set | `/speech:narrate` |

`prerequisites.json` declares the tools, with their install hints and what stops without each
one. `scripts/check.py`, the read-only report behind `/speech:setup check`, reads it.

The Python packages follow the
[on-demand dependencies convention](../../docs/contracts/on-demand-dependencies/README.md#python).
`requirements.in` pins them, `requirements.txt` hash-locks every wheel, and the SessionStart hook
(`install_python_deps_enabled`, off by default) can install them into
`${CLAUDE_PLUGIN_DATA}/python/<lock hash>-<interpreter>/` with
`pip install --require-hashes --only-binary :all:`. Nothing else installs a package; running
without them prints the one-line install command, and a failed install shows a notice at session
start with the repair command.

## Output

`words.json`:

```json
{
  "audio": "narration.wav",
  "sample_rate": 24000,
  "duration": 13.625,
  "backend": "kokoro",
  "voice": "af_heart",
  "speed": 1.0,
  "words": [
    { "word": "Hello,", "start": 0.352, "end": 0.823 },
    { "word": "world.", "start": 0.939, "end": 1.62 }
  ]
}
```

Each whitespace-separated token of the script is one entry, in script order. A word's span covers
its own sounds, not the pause after its punctuation. A token that is only punctuation, such as a
dash, spans its pause.

## Tests

```bash
bash plugins/speech/scripts/speech.test.sh
bash lib/install-python-deps.test.sh
```

Set `SPEECH_E2E_DATA_DIR` to a data directory that holds the installed packages and the model, with
espeak-ng on `PATH`, to also run a real narration.

## Configuration

A repository can commit `speech.yaml` in its convention home (default `docs/conventions`)
to set these keys, checked against
[`schemas/speech.schema.json`](schemas/speech.schema.json):

| Key | Values | Default | What it controls |
|---|---|---|---|
| `install_python_deps_enabled` | `true`, `false` | `false` | Whether the async (`"async": true`) SessionStart `install-python-deps` hook installs speech's hash-locked Python packages (numpy, onnxruntime) into the plugin data directory in the background (packages are needed only when a skill runs, not before turn 1). A user-layer value in `pluginConfigs` wins when set; otherwise this repository value overrides the plugin default ([hook enablement](../../docs/contracts/hook-enablement/README.md)). |

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `install_python_deps_enabled` | boolean | `false` | Install speech Python packages (numpy, onnxruntime) into the plugin data directory at session start. Off by default; running /speech:narrate without them prints the one-line install command. |
| `elevenlabs_model` | string | `"eleven_v4"` | Model id the elevenlabs backend uses when a run names none, one of the ids in the MODELS table of scripts/elevenlabs.py. The default matches the script's own default. |
| `openai_model` | string | `"gpt-realtime-2.1-mini"` | Model id the paid openai backend of a backend chain voices with. A Realtime model such as the default opens a Realtime session; tts-1 or gpt-4o-mini-tts posts the speech endpoint until its shutdown. Used as written, never upgraded. |
| `openai_voice` | string | `"cedar,marin"` | Voice the openai backend uses when a run names none with --voice openai:NAME: one voice, or a comma-separated list tried in order (the next is tried only when one is unavailable, such as a retired voice), such as cedar,marin. |
| `openai_instructions` | string | *(none)* | Tone, pacing and intonation the openai backend asks the model for, such as: Calm and unhurried, with short pauses between sentences. Unset sends none. |
| `model_dir` | directory | *(none)* | Folder that holds the downloaded Kokoro model set (a `kokoro-<revision>` subfolder per pin), for a larger disk or one cache shared across worktrees and plugins. Unset keeps it under the plugin data directory's models folder. |
| `key_wrapper` | string | *(none)* | Optional argv wrapper injecting OPENAI_API_KEY or ELEVENLABS_API_KEY without a shell; empty reads env only. Accepts a bare executable (no spaces) or JSON argv array like \["wrap", "--env", "{env}={secret}", "--"\]; shell strings/metacharacters are rejected. Uses PATHEXT on Windows. |

### How to set these

Set the options above for `speech@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->
