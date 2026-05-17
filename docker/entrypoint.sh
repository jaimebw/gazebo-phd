#!/usr/bin/env bash
set -e

source /opt/ros/noetic/setup.bash

if [ -f /root/apm_ws/devel/setup.bash ]; then
  source /root/apm_ws/devel/setup.bash
fi

export PATH="/usr/lib/ccache:/home/apm/ardupilot/Tools/autotest:${PATH}"
export GAZEBO_MODEL_PATH="/root/ardupilot_gazebo/models:/root/apm_ws/src/iq_sim/models:${GAZEBO_MODEL_PATH}"

exec "$@"
