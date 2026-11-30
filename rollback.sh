#!/bin/bash
# rollback.sh
# 撤销 fix-sogou.sh 对搜狗输入法做的改动：恢复其自带的 Qt 5.5.1。
#
# 用法：sudo bash rollback.sh

set -u

SOGOU=/opt/sogoupinyin/files

info() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "需要 root 权限，请用 sudo 运行"

if [ -d "$SOGOU/lib/qt5.orig" ]; then
    if [ -e "$SOGOU/lib/qt5" ]; then
        warn "$SOGOU/lib/qt5 已存在，为避免覆盖，先把当前目录改名"
        mv "$SOGOU/lib/qt5" "$SOGOU/lib/qt5.system-qt" || die "改名失败"
    fi
    mv "$SOGOU/lib/qt5.orig" "$SOGOU/lib/qt5" && info "已恢复 lib/qt5（搜狗自带 Qt 5.5.1）"
else
    warn "未找到 $SOGOU/lib/qt5.orig，可能本来就未备份"
fi

if [ -f "$SOGOU/bin/qt.conf.orig" ]; then
    [ -e "$SOGOU/bin/qt.conf" ] && mv "$SOGOU/bin/qt.conf" "$SOGOU/bin/qt.conf.system-qt"
    mv "$SOGOU/bin/qt.conf.orig" "$SOGOU/bin/qt.conf" && info "已恢复 bin/qt.conf"
fi

info "重启 fcitx"
if [ -n "${SUDO_USER:-}" ] && pgrep -x fcitx >/dev/null; then
    sudo -u "$SUDO_USER" fcitx-remote -e 2>/dev/null || true
    sleep 2
    sudo -u "$SUDO_USER" env DISPLAY="${DISPLAY:-:0}" \
        XAUTHORITY="$(getent passwd "$SUDO_USER" | cut -d: -f6)/.Xauthority" \
        nohup fcitx -d >/tmp/fcitx-restart.log 2>&1 &
    sleep 2
else
    warn "请注销重新登录，或手动执行：fcitx-remote -e && fcitx -d"
fi

echo
info "回滚完成。系统包（libqt5qml5 等）保留不影响其他程序。"
warn "注意：回滚后搜狗会恢复原本的崩溃状态。"
