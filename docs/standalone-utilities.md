# Directory trees and optional media indexing

Both commands run as separate processes. Neither runs at shell startup, installs packages, edits Git state or calls a conversion tool.

## Print a directory tree

```sh
gettree
gettree 2
gettree 3 -- '-draft photos'
```

The first form prints four levels from the current directory. A decimal depth from 1 through 64 replaces that default. A directory goes after `--`, including numeric names. Hidden entries are visible and directories sort first. The fixed ignore pattern in [gettree](../bin/gettree) covers common caches, version control, editor and build directories plus generated Dart and Python output. Use `generate-tree` for the Git-tracked Markdown document.

Bash 3.2 and a compatible `tree` are required. [Realm common-cli](https://github.com/egohygiene/realm/blob/main/catalog/capabilities.json) maps `tree` for apt, brew and Nix. Linux has a real fixture. macOS and native Termux remain candidates pending native checks, including Realm's Termux package mapping. Missing `tree` exits 127, invalid usage exits 2 and the subprocess status passes through.

## Request an Android scan

Use a native Termux shell with the `termux-api` package, coreutils and [Termux:API](https://github.com/termux/termux-api) installed from the same signing source as Termux. Review Android storage permissions for both apps. Choose only published files in accessible shared storage.

```sh
refresh-media --provider
refresh-media -- "$HOME/storage/shared/Movies/final clip.mp4"
refresh-media -r -- "$HOME/storage/shared/Movies/My album"
```

Provider inspection checks the native Bash and prefix, excludes known PRoot markers and uses a bounded read-only battery query to check communication with the companion. Battery values are discarded. This checks interoperability, without inspecting certificates or proving media access. PRoot has no supported bridge. Use the host shell. Non-native or missing providers exit 69. Restricted Android broadcasts are never attempted.

No path means usage error 2. Directories require explicit recursion. A whole-storage request would require naming that directory and selecting recursion. Prefer individual files. A recursive scan follows the provider's traversal rules, which may skip inaccessible children. Avoid directories with links to other trees. Paths with line breaks are unsupported by the provider's argument encoding.

A publishing wrapper should call this command **only after** successful publication and only when requested. Pass each published path as one quoted operand. Keep the publishing result and refresh status separate. Each request has a 60-second timeout. One failed, unreadable or unconfirmed operand makes the batch exit 1 while allowing other operands to proceed. A timeout can leave a request in flight. Exit 0 indicates positive submission counts from the [provider](https://github.com/termux/termux-api/blob/master/app/src/main/java/com/termux/api/apis/MediaScannerAPI.java). Its counts include directories and precede asynchronous MediaStore callbacks. Confirm visibility separately.

[Realm #75](https://github.com/egohygiene/realm/issues/75) owns device qualification. Record Android and package versions, signing channel, permission state, a disposable single-file and recursive test, denied access, and independently observed indexing. Avoid recording personal filenames or media.
