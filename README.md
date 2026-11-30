# 搜狗输入法 Linux 版在 Ubuntu 24.04 / Linux Mint 22.3 上无法使用的修复

> 症状：fcitx 正常运行，但搜狗输入法完全打不出中文，候选框从不出现。

## 一、问题现象

在 Linux Mint 22.3 (Zena, 基于 Ubuntu 24.04, X11, fcitx 4.2.9.9) 上：

- `fcitx` 进程在跑，环境变量正常：
  ```
  GTK_IM_MODULE=fcitx QT_IM_MODULE=fcitx XMODIFIERS=@im=fcitx
  ```
- 搜狗插件 `fcitx-sogoupinyin.so` 已被加载进 fcitx 进程
  （`grep -o '/[^ ]*\.so[^ ]*' /proc/$(pgrep -x fcitx)/maps | grep sogou` 能看到）
- 但搜狗的后端进程 `sogoupinyin-service` 从未出现 —— 一打字毫无反应

手动运行后端可以复现崩溃：

```bash
/opt/sogoupinyin/files/bin/sogoupinyin-service
```

输出（节选）：

```
/opt/sogoupinyin/files/bin/sogoupinyin-service: .../lib/libSogouShell.so: undefined symbol: qt_version_tag, version Qt_5.6
```

## 二、根因

`sogoupinyin` 4.2.1.145（2018-10-18 打包）自带的 Qt 是 **5.5.1**：

```
$ ls /opt/sogoupinyin/files/lib/qt5/lib/ | grep Qt5Core
libQt5Core.so.5
$ strings /opt/sogoupinyin/files/lib/qt5/lib/libQt5Core.so.5 | grep -E '^5\.[0-9]+\.[0-9]+'
5.5.1
$ nm -D /opt/sogoupinyin/files/lib/qt5/lib/libQt5Core.so.5 | grep -c qt_version_tag
0
```

而它的核心组件 `libSogouShell.so` 是按 **Qt 5.6** 编译的，需要符号
`qt_version_tag@Qt_5.6`。由于二进制里写死了 DT_RPATH：

```
$ readelf -d /opt/sogoupinyin/files/bin/sogoupinyin-service | grep -i rpath
RPATH  Library rpath: [$ORIGIN/../lib:$ORIGIN/../lib/qt5/lib]
```

运行时必然优先加载自带的 Qt 5.5.1，符号版本对不上，后端进程启动即崩。
**DT_RPATH 的优先级高于 `LD_LIBRARY_PATH`**，所以单纯设置 `LD_LIBRARY_PATH`
指向系统 Qt 是无效的（实测无效），这也是网上很多“改环境变量”的偏方不起作用的原因。

## 三、修复思路

让搜狗改用**系统自带的 Qt 5.15**：撤掉写死的 RPATH 目标（备份自带 Qt 目录），
并补装搜狗需要的 Qt declarative 运行库（系统默认没装）。

Qt 5 系列保持二进制向后兼容，Qt 5.15 提供从 `Qt_5.0` 到 `Qt_5.15` 的全部
`qt_version_tag` 版本符号，因此 2018 年按 5.6 编译的搜狗组件可以正常运行在 5.15 之上。

## 四、修复步骤

脚本 [`fix-sogou.sh`](fix-sogou.sh) 完成以下操作（需要 root）：

1. 安装搜狗运行所需的系统 Qt 组件：
   ```bash
   apt-get install -y --no-install-recommends \
       libqt5qml5 libqt5quick5 libqt5quickwidgets5 qml-module-qtquick2 \
       libqt5network5t64 libqt5svg5 libgsettings-qt1
   ```
2. 备份搜狗自带的 Qt 5.5.1 与 qt.conf：
   ```bash
   mv /opt/sogoupinyin/files/lib/qt5    /opt/sogoupinyin/files/lib/qt5.orig
   mv /opt/sogoupinyin/files/bin/qt.conf /opt/sogoupinyin/files/bin/qt.conf.orig
   ```
3. 重启 fcitx，确认 `sogoupinyin-service` 与 `sogoupinyin-watchdog` 正常常驻。

执行：

```bash
sudo bash fix-sogou.sh
```

然后注销重新登录，或：

```bash
fcitx-remote -e && sleep 2 && fcitx -d
```

验证：

```bash
pgrep -a -f sogoupinyin     # 应看到 sogoupinyin-service 与 sogoupinyin-watchdog
fcitx-remote                # 2 = 输入法激活
```

## 五、回滚

```bash
sudo bash rollback.sh
```

或手动：

```bash
sudo mv /opt/sogoupinyin/files/lib/qt5.orig /opt/sogoupinyin/files/lib/qt5
sudo mv /opt/sogoupinyin/files/bin/qt.conf.orig /opt/sogoupinyin/files/bin/qt.conf
fcitx-remote -e && sleep 2 && fcitx -d
```

系统包（libqt5qml5 等）可以保留，不影响其他软件。

## 六、验证环境

| 项目 | 版本 |
|---|---|
| 发行版 | Linux Mint 22.3 Zena (Ubuntu 24.04 noble) |
| 桌面 | Cinnamon / X11 |
| 输入法框架 | fcitx 4.2.9.9 |
| 搜狗输入法 | sogoupinyin 4.2.1.145（2018 年打包，自带 Qt 5.5.1） |
| 系统 Qt | 5.15.13+dfsg-1ubuntu1 |

修复后实测：`sogoupinyin-service`、`sogoupinyin-watchdog` 常驻，
`com.sogoupinyinsogouimebs_service` 已在 session dbus 注册，输入中文正常。

## 七、备注

- 如果不执着于搜狗，官方更推荐 `fcitx5 + fcitx5-chinese-addons` 或
  `ibus-libpinyin`，但搜狗官方从未提供 fcitx5 版本。
- 本文档只涉及 `/opt/sogoupinyin`（搜狗自己的安装目录）与若干 Ubuntu 官方软件包，
  不修改系统盘分区与引导。
