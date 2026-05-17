FROM osrf/ros:noetic-desktop-full-focal

SHELL ["/bin/bash", "-lc"]

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ=Etc/UTC
ENV ROS_DISTRO=noetic
ENV APM_USER=apm
ENV CATKIN_WS=/root/apm_ws
ENV ARDUPILOT_HOME=/home/apm/ardupilot
ENV GAZEBO_PLUGIN_HOME=/root/ardupilot_gazebo
ENV PATH=/usr/lib/ccache:/home/apm/ardupilot/Tools/autotest:${PATH}

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    ccache \
    cmake \
    curl \
    gazebo11 \
    geographiclib-tools \
    git \
    libgazebo11-dev \
    lsb-release \
    python3-pip \
    ros-noetic-geographic-msgs \
    ros-noetic-mavros \
    ros-noetic-mavros-extras \
    ros-noetic-uuid-msgs \
    sudo \
    wget \
 && rm -rf /var/lib/apt/lists/*

RUN useradd -m -s /bin/bash "${APM_USER}" \
 && echo "${APM_USER} ALL=(ALL) NOPASSWD:ALL" > "/etc/sudoers.d/${APM_USER}" \
 && chmod 0440 "/etc/sudoers.d/${APM_USER}"

RUN mkdir -p "${CATKIN_WS}/src" \
 && cd "${CATKIN_WS}"

RUN /opt/ros/${ROS_DISTRO}/lib/mavros/install_geographiclib_datasets.sh

RUN git clone --depth 1 https://github.com/Intelligent-Quads/iq_sim.git "${CATKIN_WS}/src/iq_sim"

RUN python3 - <<'PY'
from pathlib import Path

path = Path("/opt/ros/noetic/share/mavros/launch/apm_config.yaml")
text = path.read_text()
old = """local_position:\n  frame_id: \"map\"\n  tf:\n    send: false\n    frame_id: \"map\"\n    child_frame_id: \"fcu\"\n    send_fcu: false\n"""
new = """local_position:\n  frame_id: \"map\"\n  tf:\n    send: true\n    frame_id: \"map\"\n    child_frame_id: \"base_link\"\n    send_fcu: false\n"""
if old not in text:
    raise SystemExit("Expected MAVROS local_position block was not found in apm_config.yaml")
path.write_text(text.replace(old, new, 1))
PY

RUN git clone --depth 1 https://github.com/ArduPilot/ardupilot.git "${ARDUPILOT_HOME}"

RUN python3 -c "from pathlib import Path; path = Path('/home/apm/ardupilot/Tools/environment_install/install-prereqs-ubuntu.sh'); text = path.read_text(); needle1 = 'RELEASE_CODENAME=\$(lsb_release -c -s)\\n'; replacement1 = needle1 + 'if [ \"\${RELEASE_CODENAME}\" = \"focal\" ]; then RELEASE_CODENAME=\"jammy\"; fi\\n'; needle2 = 'APT_GET=\"sudo apt-get\"'; replacement2 = 'APT_GET=\"sudo DEBIAN_FRONTEND=noninteractive DEBCONF_NONINTERACTIVE_SEEN=true TZ=Etc/UTC apt-get --no-install-recommends\"'; needle3 = '\$PIP install \$PIP_USER_ARGUMENT --upgrade pip packaging \$SETUPTOOLS wheel'; replacement3 = '\$PIP install \$PIP_USER_ARGUMENT --upgrade pip \"packaging<22\" \"setuptools<71\" wheel'; assert needle1 in text, 'Failed to find RELEASE_CODENAME assignment in ArduPilot prereqs script'; assert needle2 in text, 'Failed to find APT_GET assignment in ArduPilot prereqs script'; assert needle3 in text, 'Failed to find pip bootstrap line in ArduPilot prereqs script'; text = text.replace(needle1, replacement1, 1).replace(needle2, replacement2, 1).replace(needle3, replacement3, 1); path.write_text(text)"

RUN chown -R "${APM_USER}:${APM_USER}" "${ARDUPILOT_HOME}" \
 && su - "${APM_USER}" -c "cd ${ARDUPILOT_HOME} && Tools/environment_install/install-prereqs-ubuntu.sh -y"

RUN python3 -m pip install --no-cache-dir future pymavlink MAVProxy

RUN git clone --depth 1 https://github.com/khancyr/ardupilot_gazebo.git "${GAZEBO_PLUGIN_HOME}" \
 && mkdir -p "${GAZEBO_PLUGIN_HOME}/build" \
 && cd "${GAZEBO_PLUGIN_HOME}/build" \
 && cmake .. \
 && make -j"$(nproc)" \
 && make install

RUN source /opt/ros/${ROS_DISTRO}/setup.bash \
 && cd "${CATKIN_WS}" \
 && catkin_make -j1

ENV GAZEBO_MODEL_PATH=/root/ardupilot_gazebo/models:/root/apm_ws/src/iq_sim/models:${GAZEBO_MODEL_PATH}
ENV GAZEBO_RESOURCE_PATH=/usr/share/gazebo-11:${GAZEBO_RESOURCE_PATH}

COPY docker/entrypoint.sh /ros_entrypoint_experimental.sh

RUN chmod +x /ros_entrypoint_experimental.sh

WORKDIR /root/apm_ws

ENTRYPOINT ["/ros_entrypoint_experimental.sh"]
CMD ["bash"]
