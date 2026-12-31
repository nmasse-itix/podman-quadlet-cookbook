##
## Makefile for Automatic Ripping Machine quadlet
##

# The container starts as root (phusion baseimage, runit, udev), then runs the
# web interface and the rippers as its "arm" user, which it renumbers to
# ARM_UID:ARM_GID at start. The files of ARM belong to that user on the host:
# 10037 (arm) and 10000 (itix-svc).
PROJECT_UID = 10037
PROJECT_GID = 10000

# MakeMKV talks to the drives through the SCSI generic devices (/dev/sgN),
# which only exist once the sg module is loaded.
TARGET_FILES += $(TARGET_CHROOT)/etc/modules-load.d/arm.conf

# Include common Makefile
include ../../scripts/common.mk

$(TARGET_CHROOT)/etc/modules-load.d/arm.conf: modules-load.d/arm.conf
	install -D -o root -g root -m 0644 $< $@

# Load sg now: modules-load.d only applies at the next boot.
install-actions-post::
	modprobe sg
