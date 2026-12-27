// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 应用对外链接与版本信息（关于页、更新检查共用）。

/// 项目开源地址（GitHub）
const String kProjectUrl = 'https://github.com/hellomyboys/KLYou';

/// Gitee 镜像仓库（国内直连）
const String kGiteeRepoUrl = 'https://gitee.com/jkljjcn/klyou';

/// Gitee 发行版页面（国内直连，免登录下载 APK）
const String kGiteeReleasesUrl = 'https://gitee.com/jkljjcn/klyou/releases';

/// 夸克网盘分享链接（国内直连，永久有效，无需梯子）
const String kQuarkShareUrl = 'https://pan.quark.cn/s/820c73744d41';

/// 夸克分享的 pwd_id（更新检查后备源用）
const String kQuarkSharePwdId = '820c73744d41';

/// GitHub 仓库（更新检查主源用）
const String kGitHubRepo = 'hellomyboys/KLYou';

/// 某版本的 Gitee Release APK 直链（国内免登录直接下载）
/// 约定：每次发版都在 Gitee 建 tag `vX.Y.Z` 的发行版，附件命名 `KLYou-X.Y.Z.apk`
String giteeApkUrl(String code) =>
    'https://gitee.com/jkljjcn/klyou/releases/download/v$code/KLYou-$code.apk';
