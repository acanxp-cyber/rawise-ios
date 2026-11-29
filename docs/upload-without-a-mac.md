# 从 Windows 上传到 App Store

这份文档解决一个具体问题：代码在 Windows 上写，而这台机器跑不了 `xcodebuild`。

答案是把编译和上传交给 GitHub 的 macOS 机器。**你不需要买 Mac。**

代价是：GitHub Actions 的 macOS runner 对私有仓库按分钟计费（约 $0.08/分钟，一次编译 2–4 分钟），公开仓库免费。App Store 上传本身不需要额外工具。

---

## 顺序：先证明能编译，再谈上传

不要一上来就配上传。**这份 Swift 代码从未被编译过**，第一次构建一定有错。按下面两步走，第一步不需要任何 Apple 账号。

### 第一步：编译（不需要 Apple 账号，不需要花钱）

1. 本地仓库已经初始化并提交好了（54 个文件，LF 行尾）。只差推到 GitHub：

   ```bash
   cd ratewise-ios
   gh auth login                                   # 只需一次，选 GitHub.com -> HTTPS -> 浏览器
   gh repo create ratewise-ios --private --source=. --push
   ```

   不想用 `gh` 就在 GitHub 网页新建空仓库，然后 `git remote add origin <地址> && git push -u origin main`。

2. 打开仓库的 **Actions** 标签页，`Build check` 会自动跑起来（推送到 main 时触发，也可以手动点 `Run workflow`）。
3. 两个 job（iOS / macOS）会各自给出**错误清单**：文件路径 + 行号 + 报错原文，最多 60 条。完整日志在 job 页面的 Artifacts 里下载。

**这一步的目的就是把"可能编译不过"变成一张确定的待修清单。** 把错误贴回来，我改。

### 第二步：上传（需要 Apple Developer Program）

只有第一步两个 job 都绿了，才往下走。

#### 2.1 加入 Apple Developer Program

<https://developer.apple.com/programs/> ，个人或公司 $99/年。**审核要 1–2 天**，个人账号有时要上传身份证件。公司账号还需要 D-U-N-S 编号。

没有这一步，任何人都无法上传——这不是技术问题。

#### 2.2 在 App Store Connect 建 App 记录

<https://appstoreconnect.apple.com/apps> → `+` → New App：

| 字段 | 填什么 |
|---|---|
| Platform | iOS（macOS 之后在同一个记录里加，或单独建） |
| Name | RateWise（若被占用，换一个，比如 RateWise — PG&E Plan Compare） |
| Primary Language | English (U.S.) |
| Bundle ID | 先在 <https://developer.apple.com/account/resources/identifiers> 注册一个，建议 `com.你的域名.ratewise` |
| SKU | 随便，内部用，如 `ratewise-ios-1` |

**Bundle ID 一旦上传过就不能改。** 定之前想清楚。

#### 2.3 建内购项

App 记录 → **Monetization → In-App Purchases** → `+`：

- Type: **Non-Consumable**
- Product ID: **`<你的 Bundle ID>.pro`**（例如 `com.yourco.ratewise.pro`）
- Price: **$19.99**（选 Tier，App Store Connect 会按地区自动换算）
- 需要上传一张审核截图（随便截 Pro 解锁后的界面即可）

Product ID 必须严格等于 `<Bundle ID>.pro`。代码里是推导出来的，不是手写的，所以只要这里填对就一致。

本地测试用的 `RateWise/Resources/Products.storekit` 里写的还是 `com.example.ratewise.pro`。如果你把 Bundle ID 改了，这个文件里的值也要一起改，否则在 Xcode 里跑沙盒购买会找不到商品（不影响上传）。

#### 2.4 生成 App Store Connect API 密钥

<https://appstoreconnect.apple.com/access/integrations/api> → **Team Keys** → `+`：

- Name: `ratewise-ci`
- Access: **App Manager**（不要 Admin，权限越小越好）

生成后：

- **Key ID**：列表里那串短码（10 位）
- **Issuer ID**：页面顶部那个 UUID
- **下载 `.p8`**：**只能下载一次**，丢了就得重新生成

#### 2.5 填进 GitHub Secrets

仓库 → **Settings → Secrets and variables → Actions → New repository secret**：

| Name | 值 |
|---|---|
| `TEAM_ID` | <https://developer.apple.com/account> → Membership details → Team ID（10 位） |
| `BUNDLE_ID` | 你在 2.2 注册的 Bundle ID |
| `API_KEY_ID` | 2.4 的 Key ID |
| `API_ISSUER_ID` | 2.4 的 Issuer ID |
| `API_PRIVATE_KEY` | 用文本编辑器打开 `.p8`，**整份内容全选复制**（含 `-----BEGIN PRIVATE KEY-----` 和 `-----END PRIVATE KEY-----`） |

#### 2.6 跑上传

Actions → **Upload to App Store** → Run workflow：

- `platform`: `ios`
- `build_number`: 比已上传过的任何 build 都大，第一次填 `1` 或 `2`
- `dry_run`: 第一次建议**勾上**——只归档，不上传，验证签名通了没有

绿了之后，去 App Store Connect → 该 App → **TestFlight**，几分钟内能看到 build。

macOS 版把 `platform` 换成 `macos` 再跑一次。注意 macOS 上架还要单独过 **Notarization** 和 macOS 版本的截图要求，见 `app-store-submission.md`。

#### 2.7 提交审核

上传成功 ≠ 上架。还要在 App Store Connect 填：

- 截图：6.9" iPhone（1320×2868）、6.5"（1242×2688）、iPad 13"（2064×2752）、Mac（2880×1800 或 2560×1600）
- 描述、关键词、支持 URL、隐私政策 URL：原文在 `app-store-submission.md`，十个语言都在里面
- App Privacy 问卷：本 App 不收集任何数据，全部选「不收集」
- 出口合规：`ITSAppUsesNonExemptEncryption` 已在 Info.plist 声明为 false，会跳过
- 审核备注：**必须写**，说明「本地计算、无账号、如何测试 Pro」（用 StoreKit 沙盒），原文在 `app-store-submission.md`

---

## 常见失败与处理

| 现象 | 原因 | 处理 |
|---|---|---|
| `No profiles for 'xxx' were found` | Bundle ID 没在 portal 注册，或 TEAM_ID 写错 | 先注册 Bundle ID；核对 Team ID |
| `The provided entity includes an attribute with a value that has already been used` | build_number 重复 | 换一个更大的数字 |
| `Invalid Signature` / 签名失败 | `.p8` 复制时少了换行或首尾行 | 重新完整复制，workflow 会补一个结尾换行 |
| `Missing required icon` | 图标未进 catalog | 确认 `Assets.xcassets/AppIcon.appiconset/icon-1024.png` 存在且 Contents.json 指向它 |
| 编译期报错 | 代码从未编译过 | 这是**预期**的，见第一步 |
| `ITMS-91053: Missing API declaration` | 隐私清单不完整 | `PrivacyInfo.xcprivacy` 已声明 UserDefaults 与文件时间戳，若报新项按提示补 |

---

## 这笔账要算清楚

- Apple Developer Program：**$99/年**，无论卖多少份都要交
- GitHub macOS 分钟：私有仓库每次上传约 3–5 分钟，按 $0.08/分钟算约 $0.4/次
- **第一年成本至少 $99，而 $19.99 一份、苹果抽 15% 后净 $16.99，需要卖 6 份才回本。**

也就是说：这个 App 在 App Store 上的第一年，盈亏平衡点是 6 份。这是算术，不是预测。真正的成本是你的时间——审核被拒、改一版、再审，一轮通常 3–7 天。
