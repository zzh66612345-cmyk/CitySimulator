# 城市模拟器 (V0.1)

原创 Android 3D 城市建设游戏基础版本。Godot 4.5.1 / GDScript / GL Compatibility。

## 本阶段
- 应用图标与横屏主菜单：继续游戏、新的游戏、设置、退出
- 原创实时 3D 城市菜单背景
- 固定种子的河谷平原地图：6×6 公里、36 个连续 1 km 地形区块、河流、山地、成片树林
- 触屏：单指平移、双指缩放及旋转；桌面也支持鼠标
- 自动保存镜头状态、读档、返回主界面、设置及运行日志
- 音频控制已预留，V0.1 不含音乐或音效；更新页检查 GitHub Releases，尚无增量更新
- 道路、建筑建设、交通和人口模拟留待下阶段开发

## 本地验证

```sh
godot --headless --editor --import --quit
godot --headless --path . -- --self-test
```

项目名与 APK 显示名称：城市模拟器。包名：com.liwei.citysimulator。
发布 APK 需要匹配版本的 Godot Android 导出模板和 Android SDK / JDK 17。

## 自动打包与安全
GitHub Actions 的 Android APK 工作流会导入、测试、导出、验证签名并上传 APK。
每次临时测试签名不同，不能保证覆盖安装。正式长期更新前须设置独立签名：
- ANDROID_KEYSTORE_BASE64
- ANDROID_KEY_ALIAS
- ANDROID_KEYSTORE_PASSWORD

这三个值仅设置为 GitHub Actions secrets，不提交至公开仓库。保留私钥的安全备份。
main 分支成功构建或推送 v* 标签会创建测试预发布版本。游戏内检查该发布渠道，增量更新尚未实现。

Noto Sans CJK 字体子集按 SIL OFL 分发，许可证见 assets/FONT-LICENSE.txt。
其他图标、地形、城市背景为本项目程序生成的原创内容。
