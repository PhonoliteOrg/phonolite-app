# Vendored crates

## vibe_picker

The VIBE shuffle picker, copied unchanged from `crates/vibe_picker` in the
phonolite-server repository at commit
`902e791703cecdb337e8f2b8b6dee82985cff13b`.

The server and the app pick songs with the same rules, so this copy must match
the server's crate. When the server's picker changes, copy the whole crate
directory here again, without its `target` directory, and update the commit
above.
