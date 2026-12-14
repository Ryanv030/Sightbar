# QuickJS

Unmodified [QuickJS 2026-06-04 source archive](https://bellard.org/quickjs/quickjs-2026-06-04.tar.xz), distributed under the MIT license in the archive and [ThirdPartyNotices.txt](../ThirdPartyNotices.txt). Keeping the original archive allows offline builds. The SHA-256 pin in [Runtime/build.sh](../Runtime/build.sh) checks the exact input before extraction.

Only the engine, number conversion, Unicode, regex and utility sources are compiled into the XPC service. No command line interpreter, module loader, standard library bindings or OS bindings are linked. Review upstream changes, update the digest, archive and license together and rerun the runtime checks when upgrading.
