# 城市模拟器 (V0.2)

原创 Android 3D 城市建设游戏基础版本。Godot 4.5.1 / GDScript / GL Compatibility。

## 本阶段
- 应用图标与横屏主菜单：继续游戏、新的游戏、设置、退出
- 原创实时 3D 城市菜单背景
- 固定种子的河谷平原地图：6×6 公里、36 个连续 1 km 地形区块、河流、山地、成片树林
- 触屏：单指平移、双指缩放及旋转；桌面也支持鼠标
- 自动保存镜头状态、读档、返回主界面、设置及运行日志
- 音频控制已预留。地图关闭远景雾效并调整自然色彩；内置资源包更新，无需退出应用安装 APK。
- 曲线河岸与缓坡河床，浅深水色；近景阔叶树、针叶树真实三维树干枝冠，远近细节切换。
- 底部建设工具：双向两车道、四车道、跨河桥、取水站、供水管线、住宅、商店、工厂、撤销。
- 两点建路/管线，建筑须靠道路；取水站须近河岸，连接管网的建筑可获得供水；建设扣除资金并保存。交通车辆、自动分区开发和完整经济模拟留待后续。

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
main 分支通过 In-game update 工作流发布兼容资源包（不发布 APK）；Android APK 工作流仅手动运行或推送 apk-v* 标签触发。游戏内检查该发布渠道，下载兼容 PCK 更新包后校验 SHA-256 并重新加载游戏。更新不覆盖引擎、Android 权限或安装包；此类变化仍需要 APK。V0.1 用户须先安装含更新框架的 V0.1.1。V0.1.1 可直接更新至 V0.2，无需重新安装。

Noto Sans CJK 字体子集按 SIL OFL 分发，许可证见 assets/FONT-LICENSE.txt。
其他图标、地形、城市背景为本项目程序生成的原创内容。

## 游戏内更新
- 更新包采用独立版本路径，不修改基础 APK。网络下载失败重试，校验失败不激活。
- 激活时保留旧版本；下次启动发现包损坏或上次启动中断时回退。
- 发布时保持 project.godot 的版本与 base_version_code、脚本 VERSION、export_presets 的版本号及工作流版本参数一致。
- 工作流包含小包本地激活、重启保留及损坏回退测试。
- 该机制仅支持兼容的游戏资源与 GDScript，不是原生 APK 二进制差分。
