# wkhtmltopdf-freebsd-build

A FreeBSD **amd64** build of [wkhtmltopdf](https://github.com/wkhtmltopdf/wkhtmltopdf) 0.12.6 for **angelcloud** runtimes that need HTML-to-PDF rendering (for example the Odoo runtime).

## Why this exists

Upstream abandoned wkhtmltopdf, and FreeBSD removed `converters/wkhtmltopdf` from the ports tree on 2025-06-02 because the port expired ("Upstream abandoned the project"). The port did not fail to build: revision `0.12.6_4` is the last one, and it compiles wkhtmltopdf's patched Qt 4.8.7 and its bundled WebKit statically. The result has no Qt dependency and needs no X server at runtime, only the X11 client libraries it links against.

This repository restores that port at build time and publishes the binaries as a tarball. It is part of the [angelcloud](../docs/architecture.md) build family.

## Artifact

A release tagged `v0.12.6` publishes:

```text
wkhtmltopdf-v0.12.6-freebsd-amd64.tar.zst
wkhtmltopdf-v0.12.6-freebsd-amd64.tar.zst.sha256
```

The tarball's top-level directory contains:

```text
bin/wkhtmltopdf
bin/wkhtmltoimage
lib/libwkhtmltox.so.0.12.6       (plus .so, .so.0, .so.0.12 links)
share/licenses/wkhtmltopdf.LICENSE
share/licenses/qt4/              (Qt and bundled WebKit license texts)
```

## Build

Build on a **FreeBSD 15.1 amd64** host with `podman`:

```sh
podman build --target output -o type=local,dest=./out -f Containerfile .
./out/bin/wkhtmltopdf --version
```

The `Containerfile` uses `docker.io/freebsd/freebsd-toolchain:15.1` and restores the port from `2f96ec0e2a99`, the last ports commit that still has it (the parent of the deletion). Only `Mk/`, `Templates/`, `Keywords/` and `converters/wkhtmltopdf/` are extracted from that tree.

The port's `configure` and `install` run with `MAKE_JOBS_NUMBER=4`. Qt 4.8.7 plus WebKit is the long part: about 25 minutes on eight native cores with four jobs, so figure on under an hour on four CI vCPUs and a few GB of scratch. The port's library and font dependencies are installed as packages first so the ports framework does not rebuild them.

Two things in the restored tree need adjusting for the current package set:

- **Perl 5.42.** The 2025 ports framework only knows Perl up to 5.40, while the 15.1 package repository installs 5.42. The Containerfile takes `Mk/Uses/perl5.mk` and `lang/perl5.42/version.mk` from a pinned later commit of the ports tree, so the framework accepts the installed Perl instead of declaring `Invalid perl5 version 5.42`.
- **Qt 4.8 shadow build.** Qt writes generated `qrc_*.cpp` files into the build tree, but its generated `INCPATH` points at `src/<module>/.rcc/release-static` in the source tree. Qt Gui then fails on `qprintdialog_unix.cpp`'s `#include "qrc_qprintdialog.cpp"`. After `configure`, the Containerfile replaces those empty source directories with symlinks to the build tree.

The Containerfile runs `wkhtmltopdf` and `wkhtmltoimage` against a small HTML file before packaging, so a broken binary fails the build instead of the release.

## Release workflow

[`.github/workflows/release.yml`](.github/workflows/release.yml) builds in a FreeBSD 15.1 VM on GitHub Actions:

- `release: published` with tag `v0.12.6` builds the amd64 tarball and attaches it to the release.
- `workflow_dispatch` with a version builds the same artifact and keeps it on the run:

```sh
gh workflow run release.yml -f version=0.12.6
```

## Runtime requirements

FreeBSD 15.1 is required: the binary links the 15.1 base `libssl.so.35` / `libcrypto.so.35` and will not load on 14.x. The tarball bundles no dependencies, but the packages below are required at runtime. Install them in the template before running a setup script or entrypoint — in angelcloud they belong in `runtime.packages`:

| Package | Why |
|---|---|
| `jpeg-turbo` | `libjpeg.so.8` |
| `png` | `libpng16.so.16` |
| `libX11` | `libX11.so.6` |
| `libXext` | `libXext.so.6` |
| `libXrender` | `libXrender.so.1` |
| `fontconfig` | `libfontconfig.so.1`, font configuration and cache |
| `freetype2` | `libfreetype.so.6` |
| `webfonts` | fonts; without them pages render as blank squares |

`pkg` pulls the transitive pieces automatically: `expat`, `gettext-runtime`, `brotli`, `libxcb`, `libXau`, `libXdmcp`, `mkfontscale`, `indexinfo`.

The base system provides `libssl.so.35`, `libcrypto.so.35`, `libc.so.7`, `libthr.so.3`, `libm.so.5`, `libc++.so.1`, `libcxxrt.so.1`, `libgcc_s.so.1`, `libz.so.6`, `libbz2.so.4` and `libsys.so.7`; no OpenSSL package is needed. There is no Qt package and no X server requirement, and `xorgproto` is build-time only.

Optional: `ca_root_nss` if the service fetches `https://` URLs.

## Use in a runtime

Extract `bin/`, `lib/` and `share/` into `/usr/local`:

```sh
zstd -dc wkhtmltopdf-v0.12.6-freebsd-amd64.tar.zst | tar -xf - -C /tmp/wkhtmltopdf
install -m 0755 /tmp/wkhtmltopdf/bin/wkhtmltopdf  /usr/local/bin/
install -m 0755 /tmp/wkhtmltopdf/bin/wkhtmltoimage /usr/local/bin/
install -m 0644 /tmp/wkhtmltopdf/lib/libwkhtmltox.so.0.12.6 /usr/local/lib/
ln -s libwkhtmltox.so.0.12.6 /usr/local/lib/libwkhtmltox.so
ln -s libwkhtmltox.so.0.12.6 /usr/local/lib/libwkhtmltox.so.0
ln -s libwkhtmltox.so.0.12.6 /usr/local/lib/libwkhtmltox.so.0.12
```

Then:

1. Make the loader find `libwkhtmltox.so.0.12.6`: run `ldconfig -m /usr/local/lib` at template build time and/or export `LD_LIBRARY_PATH=/usr/local/lib` in the entrypoint (the safer choice for a sealed jail).
2. Run `fc-cache -f` once if the `fontconfig` package trigger did not run in the template.
3. Verify with `/usr/local/bin/wkhtmltopdf --version` and a small HTML-to-PDF render.

The catalog's Odoo runtime does exactly this and pins the tarball's SHA-256. See [`../runtimes/catalog/odoo-20`](../runtimes/catalog/odoo-20).

## Versions

The port version and revision are fixed in the restored port skeleton: `0.12.6_4` (upstream `0.12.6`). The Containerfile fails if the release tag names a different upstream version. A different wkhtmltopdf source would need the port's patch series (`files/`) rebased; there is no newer upstream release.

## License

The build scripts and documentation in this repository are BSD-3-Clause; see [LICENSE](LICENSE).

The binaries are LGPL3; the tarball carries the wkhtmltopdf, Qt and bundled WebKit license texts. Keep them with any redistribution.

## Verified

The port and its two adjustments were exercised on FreeBSD 15.1-RELEASE-p6 arm64: a clean configure → symlink → install completed, and `wkhtmltopdf 0.12.6 (with patched qt)` rendered a PDF and a PNG. The same Containerfile was built with podman on that VM; its arm64 tarball unpacks and runs from `bin/`, `lib/` and `share/`. The release workflow builds the amd64 artifact on a FreeBSD 15.1 VM.
