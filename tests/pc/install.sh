#!/usr/bin/env bash
# Puts an image on a disk the way a real install does, from inside a small Fedora PC
# (this computer has no SELinux, and an install without it wouldn't be like yours).
# usage: install.sh TAG DISK [BOOT OPTIONS]   (Aphelion: a copy of base/tests/vm/install.sh that can leave the boot screen on)
set -euo pipefail
tag="$1"; disk="$2"; extra="${3:---karg plymouth.enable=0}"; w=/tmp/vm-install; mkdir -p $w
if [ ! -f $w/cloud.qcow2 ]; then
    b=https://dl.fedoraproject.org/pub/fedora/linux/releases/45/Cloud/x86_64/images
    n="$(curl -fsSL $b/ | grep -oE 'Fedora-Cloud-Base-Generic[^"<>]*\.qcow2' | head -1)"; echo "installer: $n"
    curl -fsSL "$b/$n" -o $w/cloud.qcow2
fi
qemu-img create -q -f qcow2 -b $w/cloud.qcow2 -F qcow2 $w/run.qcow2 60G
rm -f "$disk"; truncate -s 60G "$disk"
cat > $w/user-data <<EOF
#cloud-config
growpart: {mode: auto, devices: ['/']}
write_files:
  - path: /root/go.sh
    content: |
      exec > /dev/ttyS1 2>&1 < /dev/null; set -x
      for i in 1 2 3 4 5; do dnf -y install podman | tail -3; command -v podman && break; sleep 5; done
      mkdir -p /etc/containers/registries.conf.d; printf '[[registry]]\nlocation = "10.0.2.2:5000"\ninsecure = true\n' > /etc/containers/registries.conf.d/t.conf
      podman run --rm --privileged --pid=host --ipc=host -v /dev:/dev -v /var/lib/containers:/var/lib/containers --security-opt label=type:unconfined_t 10.0.2.2:5000/alloy-vm:$tag \
        bootc install to-disk --wipe --filesystem btrfs --karg console=tty0 --karg console=ttyS0 $extra --target-imgref 10.0.2.2:5000/alloy-vm:$tag /dev/vdb && echo INSTALL-OK || echo INSTALL-FAILED
      sync; poweroff
runcmd: [[bash, /root/go.sh]]
EOF
echo "instance-id: i-$tag-$RANDOM" > $w/meta-data
genisoimage -quiet -output $w/seed.iso -volid cidata -joliet -rock $w/user-data $w/meta-data
cp /usr/share/OVMF/OVMF_VARS_4M.fd $w/v.fd
timeout 2400 qemu-system-x86_64 -enable-kvm -machine q35 -cpu host -smp 4 -m 8G -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive if=pflash,format=raw,file=$w/v.fd \
    -drive file=$w/run.qcow2,if=virtio,cache=unsafe,discard=unmap -drive file="$disk",format=raw,if=virtio,cache=unsafe,discard=unmap -drive file=$w/seed.iso,media=cdrom \
    -netdev user,id=n -device virtio-net-pci,netdev=n -serial file:$w/serial.log -serial file:$w/out.log -display none
rm -f $w/run.qcow2
grep -aq '^INSTALL-OK' $w/out.log && echo installed || { tail -120 $w/out.log; echo ----; tail -20 $w/serial.log; exit 1; }
