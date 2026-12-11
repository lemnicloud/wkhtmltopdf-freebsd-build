# FreeBSD amd64 build of wkhtmltopdf for the angelbase runtime catalog.
#
# Upstream abandoned wkhtmltopdf at 0.12.6, and FreeBSD removed converters/wkhtmltopdf
# from the ports tree on 2025-06-02 only because it had expired ("Upstream abandoned
# the project"). The last port revision, 0.12.6_4, still builds: it compiles
# wkhtmltopdf's patched Qt 4.8.7 and its bundled WebKit statically, so the result
# has no Qt dependency and needs no X server at runtime (only the X11 client
# libraries it links against).
#
# The build restores the port skeleton from the last ports commit that still has
# it. Only Mk/, Templates/, Keywords/ and the port directory are extracted from
# that commit; the full tree is not needed.

ARG VERSION=0.12.6

FROM docker.io/freebsd/freebsd-toolchain:15.1 AS builder

ARG VERSION

# Parent of 70db87568178 ("converters/wkhtmltopdf: Remove expired port", 2025-06-02).
ARG PORTS_COMMIT=2f96ec0e2a9923de22e5c8351a9d7e259ad63d4e
# The 2025 ports framework only knows Perl up to 5.40, while the FreeBSD 15.1
# package repository installs Perl 5.42. These two files (pinned) teach the old
# framework about 5.42. See the perl fetch below.
ARG PERL_MK_COMMIT=a773ddf91edea74950f856377219e9feccdf7e83

ENV ASSUME_ALWAYS_YES=yes \
    BATCH=yes

# The port's library and font dependencies are installed as packages first;
# otherwise the ports framework builds them (and their own dependencies) from
# source before it gets to wkhtmltopdf.
RUN pkg install -y \
      gmake perl5 pkgconf \
      fontconfig freetype2 png jpeg-turbo \
      libX11 libXext libXrender \
      webfonts

RUN set -ex; \
      fetch -o /tmp/ports.tar.gz \
        "https://github.com/freebsd/freebsd-ports/archive/${PORTS_COMMIT}.tar.gz"; \
      mkdir -p /usr/ports; \
      tar -xzf /tmp/ports.tar.gz -C /usr/ports --strip-components=1 \
        --include '*/Mk/*' \
        --include '*/Templates/*' \
        --include '*/Keywords/*' \
        --include '*/converters/wkhtmltopdf/*'; \
      rm /tmp/ports.tar.gz; \
      test -f /usr/ports/Mk/bsd.port.mk; \
      fetch -o /usr/ports/Mk/Uses/perl5.mk \
        "https://raw.githubusercontent.com/freebsd/freebsd-ports/${PERL_MK_COMMIT}/Mk/Uses/perl5.mk"; \
      mkdir -p /usr/ports/lang/perl5.42; \
      fetch -o /usr/ports/lang/perl5.42/version.mk \
        "https://raw.githubusercontent.com/freebsd/freebsd-ports/${PERL_MK_COMMIT}/lang/perl5.42/version.mk"

WORKDIR /usr/ports/converters/wkhtmltopdf

# The version lives in the port skeleton. A release tag that disagrees with it
# would publish a mislabelled artifact, so stop instead.
RUN set -ex; \
      grep -Eq "^PORTVERSION=[[:space:]]*${VERSION}\$" Makefile

# The port expired, it did not fail to build. Drop the expiry markers so the
# ports framework lets it build.
RUN sed -i '' -e '/^DEPRECATED=/d' -e '/^EXPIRATION_DATE=/d' Makefile

# Qt 4.8.7 + WebKit is the whole build. Four jobs: the workflow VM has 4 vCPUs
# and the WebKit compile is memory-hungry.
#
# Qt 4.8's shadow build puts generated qrc_*.cpp files in the build tree but
# points INCPATH at src/<module>/.rcc/release-static in the source tree. Replace
# those empty source directories with symlinks to the build tree after configure,
# or Qt Gui fails on qprintdialog_unix.cpp's #include "qrc_qprintdialog.cpp".
# Then build; `clean` removes the work tree before the layer is committed.
RUN set -ex; \
      env MAKE_JOBS_NUMBER=4 make configure; \
      qt_src=/usr/ports/converters/wkhtmltopdf/work/qt-5db36ec; \
      build_tree=/usr/ports/converters/wkhtmltopdf/work/wkhtmltopdf-0.12.6/build/qt; \
      dirs=$(find "${qt_src}/src" -type d -name release-static -path '*/.rcc/*'); \
      test -n "${dirs}"; \
      for d in ${dirs}; do \
        rel=${d#"${qt_src}/"}; \
        mkdir -p "${build_tree}/${rel}"; \
        rm -rf "${d}"; \
        ln -s "${build_tree}/${rel}" "${d}"; \
      done; \
      mkdir -p /app/share/licenses/qt4; \
      cp "${qt_src}/LICENSE.LGPL" "${qt_src}/LICENSE.LGPLv21" \
         "${qt_src}/src/3rdparty/webkit/Source/WebKit/LICENSE" \
         "${qt_src}/src/3rdparty/webkit/Source/WebCore/LICENSE-LGPL-2.1" \
         /app/share/licenses/qt4/; \
      env MAKE_JOBS_NUMBER=4 make install clean

# wkhtmltopdf does not need an X server (see the port description), so it can be
# smoke-tested here. This also proves the bundled fonts render text.
RUN set -ex; \
      wkhtmltopdf --version; \
      printf '%s\n' '<html><body><h1>wkhtmltopdf</h1></body></html>' > /tmp/test.html; \
      wkhtmltopdf /tmp/test.html /tmp/test.pdf; \
      head -c 5 /tmp/test.pdf | grep -q '%PDF'; \
      wkhtmltoimage /tmp/test.html /tmp/test.png; \
      file /tmp/test.png | grep -q 'PNG image data'

# The ports framework installs a license summary (LICENSE) and, as LGPL3, the
# full license text from the upstream source tree (the port's LICENSE_FILE).
RUN set -ex; \
      mkdir -p /app/bin /app/lib /app/share/licenses; \
      cp -a /usr/local/bin/wkhtmltopdf /usr/local/bin/wkhtmltoimage /app/bin/; \
      cp -a /usr/local/lib/libwkhtmltox.so* /app/lib/; \
      license_dir=$(echo /usr/local/share/licenses/wkhtmltopdf-*); \
      test -f "${license_dir}/LICENSE"; \
      test -f "${license_dir}/LGPL3"; \
      cp -a "${license_dir}/LICENSE" /app/share/licenses/wkhtmltopdf.LICENSE; \
      cp -a "${license_dir}/LGPL3" /app/share/licenses/wkhtmltopdf.LGPL3

# podman build --target output -o type=local,dest=./out
FROM scratch AS output
COPY --from=builder /app/ /
