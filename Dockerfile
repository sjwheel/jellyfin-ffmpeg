# sjwheel: Tekton/BuildKit build of the jellyfin-ffmpeg8 .deb (Debian trixie, amd64).
#
# Rendered from upstream Dockerfile.in (DISTRO=debian:trixie, GCC_VER=14,
# LLVM_VER=19, LLVMSPIRVLIB_VER=19, ARCH=amd64 — matching `./build trixie amd64`),
# runs docker-build.sh as a build step, and ships only the resulting .deb files
# in a scratch image:
#
#   harbor.sjwheel.net/jellyfin/jellyfin-ffmpeg-deb:<commit>  ->  /jellyfin-ffmpeg8_<ver>_amd64.deb
#
# Note: upstream's `./build` regenerates and then deletes ./Dockerfile; don't use it on this branch.
FROM debian:trixie AS build

# Docker build arguments
ARG SOURCE_DIR=/ffmpeg
ARG ARTIFACT_DIR=/dist

# Docker run environment
ENV DEB_BUILD_OPTIONS=noddebs
ENV DEBIAN_FRONTEND=noninteractive
ENV ARCH=amd64
ENV GCC_VER=14
ENV LLVM_VER=19
ENV LLVMSPIRVLIB_VER=19
ENV SOURCE_DIR=/ffmpeg
ENV ARTIFACT_DIR=/dist
ENV TARGET_DIR=/usr/lib/jellyfin-ffmpeg
ENV DPKG_INSTALL_LIST=${SOURCE_DIR}/debian/jellyfin-ffmpeg8.install
ENV PATH=${TARGET_DIR}/bin:${PATH}
ENV PKG_CONFIG_PATH=${TARGET_DIR}/lib/pkgconfig:${PKG_CONFIG_PATH}
ENV LD_LIBRARY_PATH=${TARGET_DIR}/lib:${TARGET_DIR}/lib/mfx:${TARGET_DIR}/lib/xorg:${LD_LIBRARY_PATH}
ENV LDFLAGS="-Wl,--disable-new-dtags -Wl,-rpath=${TARGET_DIR}/lib -L${TARGET_DIR}/lib -lm"
ENV CXXFLAGS="-I${TARGET_DIR}/include $CXXFLAGS"
ENV CPPFLAGS="-I${TARGET_DIR}/include $CPPFLAGS"
ENV CFLAGS="-I${TARGET_DIR}/include $CFLAGS"
ENV CMAKE_POLICY_VERSION_MINIMUM="3.5"

# Prepare Debian build environment
RUN apt-get update \
 && apt-get dist-upgrade -y \
 && apt-get install -y apt-transport-https \
    curl ninja-build debhelper gnupg wget devscripts \
    mmv equivs git nasm pkg-config subversion dh-autoreconf \
    python3-pip zip unzip tar flex bison gperf ragel \
 && apt-get clean autoclean -y \
 && apt-get autoremove -y

# Install newer tools from pip3
RUN pip3 install $(pip3 help install | grep -o "\-\-break-system-packages") --ignore-installed pip \
 && pip3 install $(pip3 help install | grep -o "\-\-break-system-packages") meson cmake mako jinja2 pyyaml

# Avoids timeouts when using git and disable the detachedHead advice
RUN git config --global http.postbuffer 524288000 \
 && git config --global advice.detachedHead false

# Link to docker-build script
RUN ln -sf ${SOURCE_DIR}/docker-build.sh /docker-build.sh

COPY . ${SOURCE_DIR}/

# IPv6-only cluster: ftpmirror.gnu.org randomly redirects to broken IPv6 mirrors; use kernel.org.
# gitlab.freedesktop.org/mesa/libdrm moved (404) and nyanmisaka/mesa archives intermittently 503/404 on GitLab;
# use official dri.freedesktop.org and archive.mesa3d.org release tarballs instead.
RUN sed -i 's|https://ftpmirror.gnu.org/gnu/|https://mirrors.kernel.org/gnu/|g' ${SOURCE_DIR}/docker-build.sh \
 && sed -i 's|https://gitlab.freedesktop.org/mesa/libdrm/-/archive/${libdrm_ver}/libdrm-${libdrm_ver}.tar.gz|https://dri.freedesktop.org/libdrm/${libdrm_ver}.tar.xz|g; s|meson setup libdrm-${libdrm_ver} drm_build|meson setup ${libdrm_ver} drm_build|g' ${SOURCE_DIR}/docker-build.sh \
 && sed -i 's|mesa_ver="26.0-backport"|mesa_ver="26.0.8"|g; s|https://gitlab.freedesktop.org/nyanmisaka/mesa/-/archive/${mesa_ver}/mesa-${mesa_ver}.tar.gz|https://archive.mesa3d.org/mesa-${mesa_ver}.tar.xz|g' ${SOURCE_DIR}/docker-build.sh \
 && sed -i 's|wget ${fdk_aac_link}|wget --tries=10 --waitretry=5 ${fdk_aac_link}|g' ${SOURCE_DIR}/docker-build.sh

RUN /docker-build.sh

FROM scratch
COPY --from=build /dist/deb/ /
