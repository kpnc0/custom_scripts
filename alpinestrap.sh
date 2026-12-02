ORCHIDS="/tmp/.orchid/"
Time=$(date +%y%m%d%H%M%S)

copy_rootfs_to_tmp() {
    local dir="$ORCHIDS$Time.orange"
		mkdir -p /tmp/.orchid
    mkdir -p "$dir"
    tar -xzf ~/Scripts/alpine-minirootfs-3.24.4-x86_64.tar.gz -C "$dir"

		# Crucial: DNS resolving
		cp /etc/resolv.conf $dir/etc
    echo "$dir"   # caller captures it

}

chroot_to_dir() {
	printf "\e[1;33m%s\e[0m\n" "v20261128: xpzlabs"
	unshare --user --map-root-user --mount --pid --fork --mount-proc \
    chroot "$1" /bin/sh
}

DIR=$(copy_rootfs_to_tmp)
chroot_to_dir $DIR

