# Project Wingman 双偏航自动改平

飞行中按住左右偏航（默认 **Q + E** 或手柄 **LB + RB**），飞机会自动回正机翼并改平机头。绿色细框 **AUTO PILOT** 随头盔 HUD 的地平线方框移动。松开任一侧即交回手动。模组读取当前偏航按键绑定。

## Windows 安装

1. 关闭游戏。在 Steam 库中右键 Project Wingman，选“管理 → 浏览本地文件”。
2. 从 [Releases](https://github.com/Cao0220/Project-Wingman-Auto-Level/releases/latest) 下载 **YawAutoPilotHUD-Windows.zip**，将压缩包中的整个 **YawAutoPilotHUD-Setup** 文件夹拖入刚打开的游戏目录。
3. 打开拖进去的文件夹，双击 **Install.cmd**，随后从 Steam 启动游戏。

也可以把 ZIP 解压到其他位置，将游戏根目录拖到 **Install.cmd** 上。卸载时关闭游戏，按同样方式运行 **Uninstall.cmd**。完整包自带 UE4SS 3.0.1。安装器会保护已有的不同版本文件；更换旧版时，先运行旧安装包的卸载脚本。

已有兼容 UE4SS 的玩家可下载 **YawAutoPilotHUD-ModOnly.zip**，把其中的 **YawAutoPilotHUD** 文件夹拖到 UE4SS 的 **Mods** 文件夹，再启动游戏。手动安装的版本可直接移除该模组文件夹。

## 飞行控制与兼容性

俯仰和横滚目标均为 0°。PD 控制器从实际姿态变化估算角速度，分别使用 0.42 秒和 0.28 秒提前量，通过游戏原生操纵杆提前制动。油门由玩家控制。

已在 Windows Steam Build 16671873 的 PW.Mk.I 上试飞。一次 30 FPS 测试中俯仰停在约 −32°，重载任务后同组六种姿态均完成改平，原因尚未确认。

## 从源码打包

使用 Python 3 运行 `python packaging/build.py`，两个 ZIP 会生成在 `dist/`。脚本从官方发布页下载 UE4SS 3.0.1，并校验固定 SHA-256。已有官方下载包时可传入 `--loader-zip <文件路径>`。运行时附带的 MIT 许可证位于 `packaging/UE4SS-LICENSE.txt`。[UE4SS 3.0.1](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v3.0.1)
