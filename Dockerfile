FROM ubuntu:22.04

ENV DEBIAN_FRONTEND=noninteractive

# Enable llvmpipe software rendering with OpenGL 3.3 compatibility profile
ENV MESA_GL_VERSION_OVERRIDE=3.3COMPAT
ENV MESA_GLSL_VERSION_OVERRIDE=330
ENV LIBGL_ALWAYS_SOFTWARE=1
ENV DISPLAY=:99

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      ca-certificates iproute2 libgl1-mesa-glx libglib2.0-0 libstdc++6 curl xvfb socat xdotool \
          x11-xkb-utils x11-utils mesa-utils mesa-utils-bin libegl1-mesa libgbm1 imagemagick \
    && rm -rf /var/lib/apt/lists/*

RUN useradd -m -d /home/rimworld -s /bin/bash rimworld
ENV HOME=/home/rimworld

COPY --chown=rimworld:rimworld entrypoint.sh /entrypoint.sh
RUN chmod 755 /entrypoint.sh

USER rimworld
ENTRYPOINT ["/entrypoint.sh"]
