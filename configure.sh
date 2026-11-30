#!/bin/bash
# Modify default system settings

# 修改默认IP为192.168.85.1
sed -i 's/192.168.1.1/192.168.85.1/g' package/base-files/files/bin/config_generate

# 修改默认主题为argon
echo "uci set luci.main.mediaurlbase='/luci-static/argon'; uci commit luci" >> package/base-files/files/etc/uci-defaults/99-custom

# 首次启动默认关闭 WiFi
cat >> package/base-files/files/etc/uci-defaults/99-custom <<'EOF'
[ -f /etc/config/wireless ] || exit 0
uci -q set wireless.radio0.disabled='1'
uci -q set wireless.radio1.disabled='1'
uci -q set wireless.@wifi-iface[0].disabled='1'
uci -q set wireless.@wifi-iface[1].disabled='1'
uci commit wireless
wifi down
EOF

# 首次启动自动扩容 root 分区到整盘（约重启 2 次）
mkdir -p package/base-files/files/etc/uci-defaults
cat > package/base-files/files/etc/uci-defaults/70-rootpt-resize <<'EOF'
if [ ! -e /etc/rootpt-resize ] \
&& type parted > /dev/null \
&& lock -n /var/lock/root-resize
then
	ROOT_BLK="$(readlink -f /sys/dev/block/"$(awk -e \
		'$9=="/dev/root"{print $3}' /proc/self/mountinfo)")"
	ROOT_DISK="/dev/$(basename "${ROOT_BLK%/*}")"
	ROOT_PART="${ROOT_BLK##*[^0-9]}"
	ROOT_DEV="/dev/$(basename "${ROOT_BLK}")"
	parted -f -s "${ROOT_DISK}" resizepart "${ROOT_PART}" 100%
	mount_root done
	touch /etc/rootpt-resize
	# 树莓派扩分区后 PARTUUID 可能变化，改用设备路径避免无法启动
	if [ -f /boot/cmdline.txt ] && grep -q 'root=PARTUUID=' /boot/cmdline.txt; then
		sed -i "s|root=PARTUUID=[^ ]*|root=${ROOT_DEV}|" /boot/cmdline.txt
	fi
	reboot
fi
exit 1
EOF
cat > package/base-files/files/etc/uci-defaults/80-rootfs-resize <<'EOF'
if [ ! -e /etc/rootfs-resize ] \
&& [ -e /etc/rootpt-resize ] \
&& type losetup > /dev/null \
&& type resize2fs > /dev/null \
&& lock -n /var/lock/root-resize
then
	ROOT_BLK="$(readlink -f /sys/dev/block/"$(awk -e \
		'$9=="/dev/root"{print $3}' /proc/self/mountinfo)")"
	ROOT_DEV="/dev/${ROOT_BLK##*/}"
	LOOP_DEV="$(awk -e '$5=="/overlay"{print $9}' /proc/self/mountinfo)"
	if [ -z "${LOOP_DEV}" ]; then
		LOOP_DEV="$(losetup -f)"
		losetup "${LOOP_DEV}" "${ROOT_DEV}"
	fi
	resize2fs -f "${LOOP_DEV}"
	mount_root done
	touch /etc/rootfs-resize
	reboot
fi
exit 1
EOF
grep -q '70-rootpt-resize' package/base-files/files/etc/sysupgrade.conf 2>/dev/null || \
	echo -e '/etc/uci-defaults/70-rootpt-resize\n/etc/uci-defaults/80-rootfs-resize' \
	>> package/base-files/files/etc/sysupgrade.conf

# 运行时 opkg 软件源。lede 默认写的是 24.10.5，这里改到仍使用 opkg 的 24.10.8。
# 25.12 起官方源改为 apk（索引是 packages.adb），没有 Packages.gz，不能写给 opkg。
repo_default='https://downloads.openwrt.org/releases/24.10.5'
repo_tuna='https://mirrors.tuna.tsinghua.edu.cn/openwrt/releases/24.10.8'
if grep -q "$repo_default" include/version.mk; then
	sed -i "s|${repo_default}|${repo_tuna}|g" include/version.mk
else
	echo "include/version.mk 里的默认软件源已不是 ${repo_default}，请核对版本后再改" >&2
	exit 1
fi

# 0769 把 iommus 插进 timer 中断列表，dtc 编 bcm2712 设备树会失败。直接改掉这处补丁。
broken="target/linux/bcm27xx/patches-6.18/0769-Revert-arm64-dts-Revert-to-upstream.patch"
if [ -f "$broken" ]; then
	python3 - "$broken" <<'PY'
import sys
from pathlib import Path
path = Path(sys.argv[1])
text = path.read_text()
bad = "+\t\tiommus = <&iommu4>;\n"
header = "@@ -675,6 +611,7 @@"
fixed = "@@ -675,6 +611,6 @@"
if bad not in text:
    print("0769 里没有错位的 iommus，跳过")
    raise SystemExit(0)
if text.count(bad) != 1 or header not in text:
    sys.stderr.write("0769 内容和预期不一致，未修改\n")
    raise SystemExit(1)
path.write_text(text.replace(header, fixed, 1).replace(bad, "", 1))
print("已从 0769 删除错位的 iommus")
PY
fi

# lede 已内置 helloworld，已存在则跳过，避免 feeds update 报 Duplicate feed name
grep -qE '^src-git[[:space:]]+helloworld[[:space:]]' feeds.conf.default || \
	echo 'src-git helloworld https://github.com/fw876/helloworld.git' >> feeds.conf.default

# passwall
grep -qE '^src-git[[:space:]]+passwall_packages[[:space:]]' feeds.conf.default || \
	echo "src-git passwall_packages https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git;main" >> feeds.conf.default
grep -qE '^src-git[[:space:]]+passwall2[[:space:]]' feeds.conf.default || \
	echo "src-git passwall2 https://github.com/Openwrt-Passwall/openwrt-passwall2.git;main" >> feeds.conf.default

# iStore
grep -qE '^src-git[[:space:]]+istore[[:space:]]' feeds.conf.default || \
	echo "src-git istore https://github.com/linkease/istore;main" >> feeds.conf.default