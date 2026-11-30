#!/bin/bash
# fix-sogou.sh
# 修复搜狗输入法 Linux 版在 Ubuntu 24.04 / Linux Mint 22.x 上的
# "undefined symbol: qt_version_tag, version Qt_5.6" 崩溃问题。
#
# 原理：搜狗自带 Qt 5.5.1，但 libSogouShell.so 需要 Qt 5.6 的符号，
#       且二进制写死 DT_RPATH 指向自带 Qt（优先级高于 LD_LIBRARY_PATH）。
#       本脚本备份自带 Qt，让搜狗改用系统 Qt 5.15（向后兼容）。
#
# 用法：sudo bash fix-sogou.sh
# 回滚：sudo bash rollback.sh

set -u

SOGOU=/opt/sogoupinyin/files

info() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[!]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[x]\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "需要 root 权限，请用 sudo 运行"
[ -d "$SOGOU" ] || die "未找到 $SOGOU，搜狗输入法可能没装"
command -v fcitx >/dev/null || warn "未检测到 fcitx，仍继续"

info "1/4 检查并安装系统 Qt 5.15 运行库"
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    libqt5qml5 libqt5quick5 libqt5quickwidgets5 qml-module-qtquick2 \
    libqt5network5t64 libqt5svg5 libgsettings-qt1 \
  || die "apt-get 安装失败（检查网络或源）"

info "2/4 备份搜狗自带的 Qt 5.5.1"
if [ -d "$SOGOU/lib/qt5" ]; then
    if [ -e "$SOGOU/lib/qt5.orig" ]; then
        warn "$SOGOU/lib/qt5.orig 已存在，跳过备份（保留现状）"
    else
        mv "$SOGOU/lib/qt5" "$SOGOU/lib/qt5.orig" && info "已备份 lib/qt5 -> lib/qt5.orig"
    fi
else
    warn "$SOGOU/lib/qt5 不存在，可能已修复过"
fi

if [ -f "$SOGOU/bin/qt.conf" ]; then
    if [ -e "$SOGOU/bin/qt.conf.orig" ]; then
        warn "$SOGOU/bin/qt.conf.orig 已存在，跳过备份"
    else
        mv "$SOGOU/bin/qt.conf" "$SOGOU/bin/qt.conf.orig" && info "已备份 bin/qt.conf -> bin/qt.conf.orig"
    fi
else
    warn "$SOGOU/bin/qt.conf 不存在，跳过"
fi

info "3/4 检查依赖完整性"
FAIL=0
for f in "$SOGOU/bin/sogoupinyin-service" \
         "$SOGOU/lib/libSogouIme.so" \
         "$SOGOU/lib/libSogouShell.so" \
         /usr/lib/x86_64-linux-gnu/fcitx/fcitx-sogoupinyin.so; do
    [ -e "$f" ] || { warn "文件缺失: $f"; continue; }
    MISS=$(ldd "$f" 2>/dev/null | grep 'not found')
    if [ -n "$MISS" ]; then
        echo "[缺失依赖] $f"
        echo "$MISS"
        FAIL=1
    fi
done
[ "$FAIL" -eq 0 ] && info "所有搜狗组件的动态库依赖完整"

info "4/4 重启 fcitx"
if pgrep -x fcitx >/dev/null; then
    if [ -n "${SUDO_USER:-}" ]; then
        sudo -u "$SUDO_USER" fcitx-remote -e 2>/dev/null || true
        sleep 2
        sudo -u "$SUDO_USER" env DISPLAY="${DISPLAY:-:0}" \
            XAUTHORITY="$(getent passwd "$SUDO_USER" | cut -d: -f6)/.Xauthority" \
            nohup fcitx -d >/tmp/fcitx-restart.log 2>&1 &
        sleep 3
    else
        warn "未检测到 SUDO_USER，请注销重新登录或手动执行：fcitx-remote -e && fcitx -d"
    fi
else
    warn "fcitx 未在运行，请注销重新登录"
fi

echo
info "完成。验证命令："
echo "    pgrep -a -f sogoupinyin     # 应出现 sogoupinyin-service / sogoupinyin-watchdog"
echo "    fcitx-remote                # 2 = 输入法激活"
echo
warn "如果仍然无法输入，请注销并重新登录一次。"
warn "回滚：sudo bash rollback.sh"
