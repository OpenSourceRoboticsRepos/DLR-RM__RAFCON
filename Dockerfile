# RAFCON (DLR-RM) -- hierarchical state machines for robotic task programming, headless demo image.
#
# Build:
#   docker build --progress=plain -t osrr/dlr-rm__rafcon:demo .
# Run the default demo (CPU only; no GPU needed):
#   docker run --rm --cpus=3 -e NVIDIA_VISIBLE_DEVICES=void --name osrr_rafcon osrr/dlr-rm__rafcon:demo
#   -> 1) builds a hierarchical/concurrent state machine with the Python API, saves, reloads and executes it,
#      2) executes bundled state machines with the headless `rafcon_core` CLI,
#      3) runs the upstream core test-suite (pytest tests/core) and, under Xvfb, the GUI/share_elements tests
#         (DEMO_GUI_TESTS=0 to skip), and prints "[demo] RESULT: PASS|FAIL".
# GUI (optional, X11):
#   xhost +local: && docker run --rm -it -e DISPLAY -v /tmp/.X11-unix:/tmp/.X11-unix osrr/dlr-rm__rafcon:demo rafcon
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    LANG=C.UTF-8 LC_ALL=C.UTF-8

RUN apt-get update && apt-get install -y --no-install-recommends \
        python3 python3-dev python3-venv python3-pip build-essential git \
        libcairo2-dev pkg-config libgirepository1.0-dev gobject-introspection \
        gir1.2-gtk-3.0 gir1.2-gtksource-3.0 libgtk-3-0 adwaita-icon-theme-full \
        gettext xvfb xauth dbus-x11 at-spi2-core fonts-dejavu-core \
    && rm -rf /var/lib/apt/lists/*

RUN python3 -m venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH
RUN pip install "setuptools>=83" wheel

WORKDIR /rafcon
COPY . /rafcon
# Editable install of the checked-out sources + test deps (pre_build.py compiles the GTK CSS and .mo files).
RUN pip install -e . && \
    pip install "pytest>=6,<10" pytest-timeout pytest-faulthandler libsass graphviz attrs objgraph && \
    python3 pre_build.py && \
    pip check || true

ENV RAFCON_START_MINIMIZED=1
CMD ["bash", "/rafcon/docker/run_demo.sh"]
