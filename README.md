# Experimental APM + Gazebo Docker Setup

This repository now contains a Docker-based Ubuntu 20.04 / ROS Noetic environment for the experimental ArduPilot + Gazebo + MAVROS + `iq_sim` workflow described in the installation notes.

## What The Image Includes

The `Dockerfile` builds an image on top of `osrf/ros:noetic-desktop-full-focal` and automates these steps:

- Installs ROS Noetic desktop tooling on Ubuntu 20.04 via the base image.
- Installs Gazebo 11 headers, ROS Noetic `mavros`/`mavros-extras`, and build dependencies.
- Creates `/root/apm_ws`.
- Installs the MAVROS GeographicLib datasets.
- Clones `iq_sim` into the catkin workspace.
- Clones `ArduPilot`, runs `Tools/environment_install/install-prereqs-ubuntu.sh -y`, and installs `future`, `pymavlink`, and `MAVProxy`.
- Clones and builds `khancyr/ardupilot_gazebo`.
- Builds the catkin workspace after `iq_sim` is added.
- Applies the `apm_config.yaml` `local_position` change from the setup instructions during image build.

## Files

- [Dockerfile](/Users/jaimebw/Developer/gazebo/Dockerfile)
- [docker/entrypoint.sh](/Users/jaimebw/Developer/gazebo/docker/entrypoint.sh)
- [docker-compose.yml](/Users/jaimebw/Developer/gazebo/docker-compose.yml)

The entrypoint sources both `/opt/ros/noetic/setup.bash` and `/root/apm_ws/devel/setup.bash`, and exports the ArduPilot and Gazebo-related environment variables automatically for interactive shells.

## Build

```bash
docker build --platform linux/amd64 -t gazebo-apm-noetic .
```

Or with Compose:

```bash
docker compose build
```

## Runtime Notes

This image installs the software stack, but the full simulation workflow still has a few practical runtime constraints:

- Gazebo GUI access usually requires X11 forwarding or an equivalent display bridge from the host.
- ROS multi-process workflows are typically easiest with `--network host` on Linux.
- On macOS, `--network host` does not behave like native Linux host networking, so MAVROS and SITL UDP wiring may need explicit port publishing and endpoint overrides.
- Some Gazebo GUI workflows also need extra container flags such as mounted X11 sockets, `DISPLAY`, or additional GPU/OpenGL settings depending on the host.
- The included `docker-compose.yml` is Linux-oriented because it uses `network_mode: host` and mounts `/tmp/.X11-unix`.
- On Apple Silicon hosts, this setup currently needs `linux/amd64` because the `osrf/ros:noetic-desktop-full-focal` base image is not published for `arm64`.

## Expected In-Container Paths

- Catkin workspace: `/root/apm_ws`
- MAVROS config edited during build: `/opt/ros/noetic/share/mavros/launch/apm_config.yaml`
- ArduPilot checkout: `/home/apm/ardupilot`
- ArduPilot Gazebo plugin: `/root/ardupilot_gazebo`

## Instructions

### Native Ubuntu 20.04 Install

If you want to avoid Apple Silicon `amd64` emulation issues, a native Ubuntu 20.04 `x86_64` machine is the better path for this stack.

Install ROS Noetic first, including catkin tooling:

```bash
sudo apt update
sudo apt install -y ros-noetic-desktop-full python3-catkin-tools python3-wstool python3-rosinstall-generator python3-rosdep python3-pip git
```

Initialize `rosdep` if this machine has not used ROS before:

```bash
sudo rosdep init
rosdep update
```

Create the workspace:

```bash
mkdir -p ~/apm_ws/src
cd ~/apm_ws
catkin init
source /opt/ros/noetic/setup.bash
```

Install MAVROS and MAVLink from source:

```bash
cd ~/apm_ws
wstool init ~/apm_ws/src
rosinstall_generator --upstream mavros | tee /tmp/mavros.rosinstall
rosinstall_generator mavlink | tee -a /tmp/mavros.rosinstall
wstool merge -t src /tmp/mavros.rosinstall
wstool update -t src
rosdep install --from-paths src --ignore-src --rosdistro noetic -y
catkin build
source ~/apm_ws/devel/setup.bash
```

Install GeographicLib datasets:

```bash
sudo ~/apm_ws/src/mavros/mavros/scripts/install_geographiclib_datasets.sh
```

Clone `iq_sim`:

```bash
cd ~/apm_ws/src
git clone https://github.com/Intelligent-Quads/iq_sim.git
```

Install ArduPilot and MAVProxy:

```bash
cd ~
git clone https://github.com/ArduPilot/ardupilot.git
cd ~/ardupilot
Tools/environment_install/install-prereqs-ubuntu.sh -y
. ~/.profile
python3 -m pip install --user future pymavlink MAVProxy
```

Install the ArduPilot Gazebo plugin:

```bash
cd ~
git clone https://github.com/khancyr/ardupilot_gazebo.git
cd ~/ardupilot_gazebo
mkdir build
cd build
cmake ..
make -j"$(nproc)"
sudo make install
```

Add the shell environment:

```bash
echo 'source /opt/ros/noetic/setup.bash' >> ~/.bashrc
echo 'source ~/apm_ws/devel/setup.bash' >> ~/.bashrc
echo 'export PATH=$PATH:$HOME/ardupilot/Tools/autotest' >> ~/.bashrc
echo 'export PATH=/usr/lib/ccache:$PATH' >> ~/.bashrc
echo 'source /usr/share/gazebo/setup.sh' >> ~/.bashrc
echo 'export GAZEBO_MODEL_PATH=$HOME/ardupilot_gazebo/models:$HOME/apm_ws/src/iq_sim/models' >> ~/.bashrc
source ~/.bashrc
```

Rebuild the workspace after adding `iq_sim`:

```bash
cd ~/apm_ws
catkin build
source ~/apm_ws/devel/setup.bash
```

Apply the MAVROS config change in `~/apm_ws/src/mavros/mavros/launch/apm_config.yaml`:

```yaml
local_position:
  frame_id: "map"
  tf:
    send: true
    frame_id: "map"
    child_frame_id: "base_link"
    send_fcu: false
```

Then use the stack with three terminals:

1. Gazebo:

```bash
roslaunch iq_sim runway.launch
```

2. ArduPilot SITL:

```bash
cd ~/ardupilot/ArduCopter
sim_vehicle.py -v ArduCopter -f gazebo-iris --console -m --streamrate=100
```

3. MAVROS:

```bash
roslaunch iq_sim apm.launch
```

First-run SITL commands:

```bash
param set GUID_OPTIONS 8
param set MOT_THST_EXPO 0.0
mode GUIDED
arm throttle
takeoff 3
```

If MAVROS reports `udp0: sendto: Invalid argument`, inspect the `--out` endpoint printed by the SITL terminal and update `~/apm_ws/src/iq_sim/launch/apm.launch` accordingly.

### Linux Host Setup

Allow local Docker containers to use your X server before starting Gazebo:

```bash
xhost +local:docker
```

Build and start the container:

```bash
docker compose build
docker compose up -d
```

Open an interactive shell in the running container:

```bash
docker compose exec apm-gazebo bash
```

Open three shells for the ROS/Gazebo workflow:

```bash
docker compose exec apm-gazebo bash
docker compose exec apm-gazebo bash
docker compose exec apm-gazebo bash
```

When you are done, you can stop the container with:

```bash
docker compose down
```

### Manual `docker run` Alternative

If you do not want Compose, this is the equivalent Linux-oriented command:

```bash
docker run -it --rm \
  --name gazebo-apm-noetic \
  --platform linux/amd64 \
  --network host \
  -e DISPLAY=$DISPLAY \
  -e QT_X11_NO_MITSHM=1 \
  -e XAUTHORITY=$XAUTHORITY \
  -v /tmp/.X11-unix:/tmp/.X11-unix:rw \
  -v $XAUTHORITY:$XAUTHORITY:ro \
  -v "$(pwd)":/workspace:rw \
  gazebo-apm-noetic
```

### macOS Notes

The included Compose file is not a drop-in solution for macOS. Docker Desktop does not provide true host networking and does not expose `/tmp/.X11-unix` the same way as Linux.

If you need this on macOS, plan on:

- Running an X server such as XQuartz.
- Exporting `DISPLAY` for the container.
- Replacing `network_mode: host` with explicit `ports:` mappings.
- Potentially editing `iq_sim/launch/apm.launch` so MAVROS points at the reachable SITL UDP endpoint instead of assuming Linux host networking.

## Basic Usage Reference

Once the container is running with the right display and networking configuration, the intended workflow still matches the original instructions:

1. Terminal 1:

```bash
roslaunch iq_sim runway.launch
```

2. Terminal 2:

```bash
cd /home/apm/ardupilot/ArduCopter
sim_vehicle.py -v ArduCopter -f gazebo-iris --console -m --streamrate=100
```

Wait a few seconds for autoconfiguration to finish, then set these once from the SITL console:

```bash
param set GUID_OPTIONS 8
param set MOT_THST_EXPO 0.0
```

Take off with:

```bash
mode GUIDED
arm throttle
takeoff 3
```

3. Terminal 3:

```bash
roslaunch iq_sim apm.launch
```

4. Optional telemetry shell:

```bash
rostopic list
rostopic echo /mavros/state
```

If MAVROS reports `udp0: sendto: Invalid argument`, inspect the `--out` endpoint printed by the SITL terminal and update the `fcu_url` in `iq_sim/launch/apm.launch` accordingly.

## Notes

- The image is intentionally oriented toward experimentation rather than a minimal production container.
- On Apple Silicon, the image is built under `linux/amd64` emulation and uses ROS binary `mavros` packages instead of source-building MAVROS, because the source build path was unstable under emulation.
- The Docker build depends on upstream GitHub repositories and Ubuntu/ROS package availability at build time.
- The ArduPilot prerequisite script installs a broad dependency set, so the final image will be fairly large.
