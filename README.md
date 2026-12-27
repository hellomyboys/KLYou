# KLYou

新疆昆仑科技学院（`xjklkju.edu.cn`）的课表 / 校园信息查询 App，基于开源项目 [traintime_pda（XDYou）](https://github.com/BenderBlog/traintime_pda) 1.6.10 改造，使用 Flutter 开发，按 Mozilla Public License 2.0 授权。

> 非学校官方软件，个人开发，仅供学习交流使用。数据来自学校教务与一卡通接口，接口变化时可能失效。

## 截图

| 校园信息查询（主页） | 课表（二级页面） | 成绩查询 |
| :---: | :---: | :---: |
| <img src="screenshots/home.png" width="220"> | <img src="screenshots/classtable.png" width="220"> | <img src="screenshots/score.png" width="220"> |

| 培养方案 | 计划完成情况 | 电费 |
| :---: | :---: | :---: |
| <img src="screenshots/plan.png" width="220"> | <img src="screenshots/completion.png" width="220"> | <img src="screenshots/electricity.png" width="220"> |

| 消费记录（只看水费） |
| :---: |
| <img src="screenshots/trade.png" width="220"> |

## 功能

### 校园信息查询（主页）
- **自动检查更新**：打开主页时自动检查新版本，有更新时主页顶部出现「有新版本发布，请立刻更新！」提醒，点开可看更新内容并一键下载（优先 Gitee 直链，打不开可点「夸克网盘」备用）；设置 → 程序信息里也可手动「检查软件更新」（GitHub Releases 与夸克网盘双来源，国内直连可用）
- **课表卡**：显示今日 / 明日课程摘要，点进去是完整课表页
- **课表**：按周拉取整个学期（20 周）并离线缓存；周次切换、课程详情、当前时间线、手动添加自定义课程
- **成绩查询**：搜索课程、按学期筛选、点课程多选统计 GPA / 加权均分 / 学分、查看成绩明细
- **学期列表**：列出教务返回的全部学期与起止日期，一键切换当前学期
- **培养方案**：按课程类别分组的课程清单（课程代码、必修 / 选修、学分、学时）
- **完成情况**：已修 / 应修学分与进度、各类别完成进度、每门课是否通过
- **电费**：选择公寓 → 楼栋 → 房间（可搜索房号）后记住选择，显示校园卡余额与剩余电量
- **消费记录**：消费 / 充值 / 补助切换、日期范围选择、只看水费（水控）筛选、翻页加载
- 主页右上角铅笔进入编辑模式：拖动排序、隐藏卡片

### 课表与提醒
- 自动按周拉取本学期课表（20 周），离线可用
- 导出课表图片、ICS 导出 / 系统日历同步
- 通知栏常驻「下一节课」、锁屏课表壁纸、桌面小组件
- 上课提醒 / 下课提醒 / 上课自动勿扰 / 节假日不打扰（默认关闭，可在设置中开启）
- JSON 备份与恢复、主题 / 语言 / 字体 / 课表样式等个性化设置

## 安装

- **Gitee 发行版（国内直连，免登录直接下载，推荐）**：<https://gitee.com/jkljjcn/klyou/releases>
- **夸克网盘（国内直连，永久有效，无需梯子）**：<https://pan.quark.cn/s/820c73744d41>（进入后保存到网盘再下载）
- GitHub Releases（需能正常访问 GitHub）：<https://github.com/hellomyboys/KLYou/releases>
- 下载最新 APK 直接安装（需 Android 9+，minSdk 28）
- 覆盖安装旧版本即可升级（同一包名 `cn.edu.xjklkju.kebiao`），登录态与本地设置会保留

## 构建

环境要求：Flutter 3.50.x（Dart 3.8+）、JDK 21、Android SDK（compileSdk 37 / targetSdk 34 / minSdk 28）。

```bash
flutter pub get
flutter build apk --release --target-platform android-arm64
```

产物在 `build/app/outputs/flutter-apk/app-release.apk`。大陆网络环境可先设置镜像：

```bash
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
```

图标与启动图素材由 `tool/icon_gen/` 下的 Python 脚本生成（需要 Pillow）：

```bash
python tool/icon_gen/klkju_make_icons.py     # 生成 assets/ 图标素材
flutter pub run flutter_launcher_icons        # 生成 Android / iOS 各尺寸图标
python tool/icon_gen/klkju_round_splash.py   # 给启动图加圆角
```

## 数据来源与说明

- 教务接口（课表、学期、成绩、培养方案、计划完成情况）：学校「昆仑e服」小程序同款后端 `jw.xjklkju.edu.cn`
- 一卡通接口（电费、交易记录）：`ecard.xjklkju.edu.cn`，用统一身份认证的 idToken 换 accessToken 调用
- 学号、密码与登录令牌只保存在本机，不上传到任何第三方服务器
- 仅做个人信息查询，不修改教务 / 一卡通任何数据
- 接口为抓包分析所得，非官方文档；学校升级后可能失效

## 目录结构

```
lib/
  repository/klkju/     昆仑教务与一卡通接口层（签名、登录、课表、成绩、培养方案、一卡通）
  controller/           课表 / 学期控制器
  page/
    homepage/           校园信息查询主页（课表卡 + 各类小格子 + 编辑模式）
    classtable/         课表页面
    score/              成绩查询页
    plan/               培养方案 / 计划完成情况页
    ecard/              电费、房间选择、消费记录页
    setting/            设置（含「关于本程序」）
    login/              登录页
  model/                数据模型
  themes/               主题与配色
tool/icon_gen/          图标 / 启动图生成脚本
test/                   单元测试与 fixtures
screenshots/            README 截图
```

## 致谢

- [traintime_pda（XDYou）](https://github.com/BenderBlog/traintime_pda) —— 本项目的基础框架、课表组件与全部通用扩展均来自它，感谢 BenderBlog Rodriguez 及所有贡献者
- 原版图标作者 lsy223622；新版 KLYou 图标为自制，版式参考原版

## 开源协议

本项目遵循 [Mozilla Public License 2.0](LICENSE)。基于 traintime_pda 修改而来的部分版权归原作者所有，新增与修改部分同样以 MPL-2.0 授权。

## Star

觉得本软件有用的话，请给我一个 star ⭐

- GitHub 项目地址：<https://github.com/hellomyboys/KLYou>
- Gitee 镜像仓库（国内直连）：<https://gitee.com/jkljjcn/klyou>
