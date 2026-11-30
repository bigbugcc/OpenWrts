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

# Hello World
echo 'src-git helloworld https://github.com/fw876/helloworld' >>feeds.conf.default

# passwall
echo "src-git passwall_packages https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git;main" >> feeds.conf.default
echo "src-git passwall2 https://github.com/Openwrt-Passwall/openwrt-passwall2.git;main" >> feeds.conf.default

# iStore
echo "src-git istore https://github.com/linkease/istore;main" >> feeds.conf.default