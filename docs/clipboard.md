# Clipboard command

`cb` is Mantle's standalone clipboard command. Copy remains the default;
reads and dependency inspection are explicit operations. It runs independently
of shell activation and adds no clipboard operation to startup.

```sh
cb -- hello world
printf 'two lines\n\n' | cb --quiet
cb --file ./notes.txt
cb --read > ./clipboard.txt
cb --print-backend
cb --doctor
cb --read --doctor
```

Inline arguments are joined with one space and no added newline. File/stdin
input streams directly to the provider. `--read` forwards provider output
without a Mantle success message or added newline. The clipboard provider
still owns text encoding, newline conversion and supported clipboard formats;
this is not a cross-platform binary clipboard format guarantee.

`--file -` explicitly selects stdin. `--` makes subsequent arguments literal.
Use file/stdin input for content that should stay out of process arguments.
`--read` and `--doctor` reject copy input. `--quiet` suppresses only the copy
success message on stderr. Provider failure statuses are retained.

## Backend selection

`--backend NAME` overrides `CB_BACKEND`, whose default is `auto`. A forced
backend checks the command required for the selected operation; it can be
used without automatic platform/display detection.

| Backend name | Copy command | Read command |
| --- | --- | --- |
| `pbcopy` | `pbcopy` | `pbpaste` |
| `wl-copy` | `wl-copy` | `wl-paste --no-newline` |
| `xclip` | `xclip -selection clipboard` | `xclip -selection clipboard -o` |
| `xsel` | `xsel --input --clipboard` | `xsel --output --clipboard` |
| `clip.exe` | `clip.exe` | Unsupported |
| `powershell.exe` | `Set-Clipboard` through stdin | `Get-Clipboard -Raw` through console output |
| `win32yank.exe` | `win32yank.exe -i` | `win32yank.exe -o` |
| `termux` | `termux-clipboard-set` | `termux-clipboard-get` |
| `termux-host` | Explicit host-directory setter | Explicit host-directory getter |
| `osc52` | Bounded terminal escape sequence | Unsupported |

Automatic selection uses this order, checking each candidate's operation:

1. An explicitly configured Termux host directory. If its selected command is
   unavailable, stop rather than copying to a different clipboard.
2. Native Termux API commands when `TERMUX_VERSION` is nonempty or `PREFIX`
   identifies the Termux application prefix.
3. macOS `pbcopy`/`pbpaste`.
4. WSL/Windows POSIX shells: win32yank, then clip.exe for copy, then PowerShell.
5. Wayland with `WAYLAND_DISPLAY`; X11 with `DISPLAY`, preferring xclip to xsel.
6. Explicitly enabled OSC 52 for copy to a usable terminal.

Installed Wayland/X11 commands alone do not select a desktop session. A read
does not require the corresponding setter to be installed. For example,
`cb --read --backend pbcopy` requires `pbpaste`.

## Inspection

`--print-backend` retains the one-line backend name contract. `--doctor`
prints the selected backend, selected operation, and copy/read dependency
states (`available`, `missing`, or `unsupported`). The two inspection options
are separate modes. Neither executes a clipboard provider or reads stdin.

These checks establish command presence and local selection gates, not API
permission, display connectivity, terminal acceptance or a live copy/read
roundtrip. Output contains no clipboard payload or environment values.
`DEBUG=1` adds only the selected backend name to stderr.

## Android and PRoot

The `termux` backend uses an independently installed, compatible Termux:API
application and clipboard commands. Android permission and background limits
remain host-specific. Mantle does not install the application or change
permissions.

For a PRoot guest, explicitly expose a directory containing the host's
`termux-clipboard-set` and `termux-clipboard-get`, with their interpreter and
API access usable from that guest, then select that directory:

```sh
CB_TERMUX_HOST_BIN=/absolute/exposed/host/bin cb --doctor
CB_TERMUX_HOST_BIN=/absolute/exposed/host/bin cb --file ./notes.txt
CB_TERMUX_HOST_BIN=/absolute/exposed/host/bin cb --read
```

The directory is a literal absolute path, including when it contains spaces.
Only those two fixed filenames are invoked. This setting does not accept shell
fragments. Mantle does not enter a guest, add mounts or expose credentials;
Realm owns optional environment provisioning. A missing command is reported
without printing the private directory.

## OSC 52 copy fallback

Enable the fallback for a deliberate copy into the terminal running `cb`:

```sh
CB_OSC52=1 cb --backend osc52 --file ./notes.txt
CB_OSC52=1 CB_OSC52_MAX_BYTES=4096 cb --backend osc52 -- hello
```

`CB_OSC52` accepts `0` or `1` and defaults to `0`. The selected input limit is
a decimal integer from 1 through 100000 bytes, defaulting to 100000. Invalid
settings are rejected before provider access. The encoder reads at most the
limit plus one byte and checks the raw byte count before emitting any escape
sequence. Empty input is a valid explicit clipboard clear request.

OSC 52 requires stdout to be a terminal with a nonempty, non-`dumb` `TERM`.
It never opens `/dev/tty` or writes clipboard escapes to redirected stdout.
With `TMUX` set it emits one tmux passthrough wrapper; passthrough must already
be allowed by that tmux/terminal configuration. The terminal can reject or
truncate requests below Mantle's bound. Nested multiplexers and individual
emulators require their own qualification. No portable read is available.

`dd`, `base64`, and `tr` are required only for this fallback. The only retained
payload variable holds bounded base64, and the command creates no payload
temporary file. A terminal escape successfully written is an emitted request,
not acknowledgement that the system clipboard changed.

## Exit statuses and qualification

| Status | Meaning |
| --- | --- |
| `0` | Provider operation or dependency inspection succeeded; OSC 52 request emitted. |
| `64` | Invalid arguments or literal configuration. |
| `65` | OSC 52 input exceeded its bound; no escape emitted. |
| `66` | Copy input is not a readable regular file. |
| `69` | No usable automatic backend, unsupported read, or terminal gate refused. |
| `127` | A forced backend lacks its required executable. |
| Other nonzero | Provider or encoder status, preserved. |

The isolated [behavioral tests](../tests/bin/cb.bats) hide host providers,
substitute every clipboard/API command, and capture OSC 52 bytes in a private
PTY without a terminal emulator. They cover raw input/output, operation-aware
selection, refusal, provider failure and terminal bounds without reading or
writing a real clipboard. Native Android/PRoot, Windows, macOS and actual
emulator/tmux roundtrips remain separate host acceptance, tracked under
[Mantle #65](https://github.com/egohygiene/mantle/issues/65) and the
[shared reconciliation queue](https://github.com/egohygiene/.github/issues/96).
