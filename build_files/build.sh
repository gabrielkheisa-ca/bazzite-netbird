#!/usr/bin/env bash
set -euo pipefail

# 1. Remove strictly non-work gaming & Bazzite branding packages
dnf5 remove -y \
    steam \
    steam-devices \
    lutris \
    gamescope \
    gamescope-libs \
    terra-gamescope \
    terra-gamescope-libs.x86_64 \
    terra-gamescope-libs.i686 \
    mangohud \
    terra-mangohud.x86_64 \
    terra-mangohud.i686 \
    gnome-rounded-blur \
    bazzite-logos || true

# Restore standard Fedora logos & Workstation release metadata packages
dnf5 install -y --nodocs fedora-logos fedora-release-workstation || true

# 2. Remove pre-seeded Steam bootstrap and Bazzite desktop shortcuts (leaves /var/home untouched)
rm -rf \
    /usr/share/ublue-os/steam* \
    /usr/share/applications/steam.desktop \
    /usr/share/applications/*bazzite* \
    /etc/skel/.local/share/Steam \
    /etc/skel/.steam \
    /etc/skel/.config/autostart/*steam* \
    /etc/xdg/autostart/*steam*

# 3. Create NetBird yum repository configuration
cat <<'EOF' > /etc/yum.repos.d/netbird.repo
[netbird]
name=netbird
baseurl=https://pkgs.netbird.io/yum/
enabled=1
gpgcheck=1
gpgkey=https://pkgs.netbird.io/yum/repodata/repomd.xml.key
repo_gpgcheck=1
EOF

# 4. Install NetBird, NetBird UI, rclone, and KVM Virtualization Stack
dnf5 install -y --nodocs --setopt=tsflags=noscripts \
    netbird \
    netbird-ui \
    iotop-c \
    ncdu \
    rclone \
    htop \
    libvirt-daemon-kvm \
    libvirt-client \
    qemu-kvm \
    gocryptfs \
    virt-install

# 5. Enable libvirtd and NetBird via systemd presets
mkdir -p /usr/lib/systemd/system-preset
cat <<'EOF' > /usr/lib/systemd/system-preset/99-custom-services.preset
enable netbird.service
enable libvirtd.service
EOF

# 6. Explicitly create the NetBird systemd unit file
cat <<'EOF' > /usr/lib/systemd/system/netbird.service
[Unit]
Description=NetBird daemon
After=network.target network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/bin/netbird service run
Restart=always
RestartSec=5
KillMode=process

[Install]
WantedBy=multi-user.target
EOF

# 7. Define transient /var state via systemd-tmpfiles
mkdir -p /usr/lib/tmpfiles.d
cat <<'EOF' > /usr/lib/tmpfiles.d/custom-build.conf
d /var/cache/libvirt 0711 root root - -
d /var/cache/libvirt/qemu 0750 root root - -
EOF

# 8. Override OS release & image metadata to report as standard Fedora Workstation
FEDORA_VER=$(grep -E '^VERSION_ID=' /usr/lib/os-release | cut -d'=' -f2 | tr -d '"')

cat <<EOF > /usr/lib/os-release
NAME="Fedora Linux"
VERSION="${FEDORA_VER} (Workstation Edition)"
RELEASE_TYPE=stable
ID=fedora
VERSION_ID=${FEDORA_VER}
VERSION_CODENAME=""
PLATFORM_ID="platform:f${FEDORA_VER}"
PRETTY_NAME="Fedora Linux ${FEDORA_VER} (Workstation Edition)"
ANSI_COLOR="0;38;2;60;110;180"
LOGO=fedora-logo-icon
CPE_NAME="cpe:/o:fedoraproject:fedora:${FEDORA_VER}"
DEFAULT_HOSTNAME="fedora"
HOME_URL="https://fedoraproject.org/"
DOCUMENTATION_URL="https://docs.fedoraproject.org/en-US/fedora/f${FEDORA_VER}/"
SUPPORT_URL="https://ask.fedoraproject.org/"
BUG_REPORT_URL="https://bugzilla.redhat.com/"
REDHAT_BUGZILLA_PRODUCT="Fedora"
REDHAT_BUGZILLA_PRODUCT_VERSION=${FEDORA_VER}
REDHAT_SUPPORT_PRODUCT="Fedora"
REDHAT_SUPPORT_PRODUCT_VERSION=${FEDORA_VER}
VARIANT="Workstation Edition"
VARIANT_ID=workstation
EOF

ln -sf ../usr/lib/os-release /etc/os-release

if [ -f /usr/share/ublue-os/image-info.json ]; then
    cat <<EOF > /usr/share/ublue-os/image-info.json
{
  "image-name": "fedora-workstation",
  "image-flavor": "workstation",
  "image-vendor": "fedora",
  "image-ref": "ostree-image-signed:docker://ghcr.io/ublue-os/bazzite-gnome:stable",
  "image-tag": "stable",
  "base-image-name": "silverblue",
  "fedora-version": "${FEDORA_VER}"
}
EOF
fi

if command -v plymouth-set-default-theme >/dev/null 2>&1; then
    plymouth-set-default-theme spinner || true
fi

cat <<'EOF' > /etc/issue
\S
Kernel \r on an \m (\l)

EOF
cp /etc/issue /etc/issue.net

# 9. Comprehensive cleanup
dnf5 clean all
rm -rf \
    /etc/yum.repos.d/netbird.repo \
    /var/cache/libdnf5/* \
    /var/lib/dnf/* \
    /var/log/dnf* \
    /run/dnf \
    /run/gluster \
    /tmp/* \
    /var/tmp/*