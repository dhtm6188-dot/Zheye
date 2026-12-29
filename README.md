<p align="center"><img src="docs/images/icon.png" width="54" alt="折页图标"></p>

<h1 align="center">折页 · Zheye</h1>

<p align="center">在 Mac 上重排 PDF、繁体转简体、离线英译中，生成适合 iPhone 阅读的 EPUB。</p>
<p align="center"><strong>简体中文</strong> · <a href="README.en.md">English</a>　｜　<a href="https://github.com/dhtm6188-dot/Zheye/releases/latest">下载 Mac 版</a>　｜　<a href="LICENSE">MIT</a></p>

![折页 1.17 的 32 秒演示。将繁体《孫子兵法》转为简体，把英译本离线译成中文，选择纯中文或中英对照，再隔空投送到 iPhone。](docs/images/demo-zh.webp)

<p align="center"><a href="https://raw.githubusercontent.com/dhtm6188-dot/Zheye/main/docs/images/demo-zh.webp">查看原尺寸动图 · 2000 × 1096</a>　·　<a href="https://raw.githubusercontent.com/dhtm6188-dot/Zheye/main/docs/images/demo-zh.gif">小体积 GIF · 1.5 MB</a></p>

**同一本书，两种来源。** 动图先把《孫子兵法》的繁体原文排成简体 EPUB，再用 Lionel Giles 的英文译本演示离线翻译。两次转换都在 Mac 上完成。手机和系统投送界面为示意，书页使用实际导出的正文和样式，翻译等待时间已缩短。

[下载繁体 PDF](https://zh.wikisource.org/api/rest_v1/page/pdf/%E5%AD%AB%E5%AD%90%E5%85%B5%E6%B3%95) · [下载英文 PDF](https://sites.ualberta.ca/~enoch/Readings/The_Art_Of_War.pdf) · [旧书更新说明](#一本书一个阅读位置)

## 1.17 新功能

### 繁体转简体，保留原来的用词

导入 PDF 或 UTF-8 TXT，在「解析完成」或「书籍排版」里找到 **中文处理**。第一次使用时默认只转字形。切换选项时，折页从原文重新排版，不必再做 OCR。下次导入会沿用你上次的选择。

| 中文处理 | 用词示例 |
| --- | --- |
| 保留原文 | 電腦軟體、網路、滑鼠、計程車 |
| **繁体转简体 · 保留原用词（默认）** | 电脑软体、网路、滑鼠、计程车 |
| 繁体转简体 · 改用大陆常用词 | 电脑软件、网络、鼠标、出租车 |

![同一段《孙子兵法》在保留原文和默认简体模式下的实际 EPUB 排版](docs/images/scripts-zh.png)

正文、章节、目录和书名使用本地词典，作者姓名只转字形。折页使用 [OpenCC 词典数据](https://github.com/BYVoid/OpenCC) 和 Swift 短语匹配，详见[第三方声明](Resources/Chinese/NOTICE)。遇到人名、地名及历史用语，建议对照原文。

### 离线英译中，选纯中文或中英对照

1. 使用 macOS 15 或更新版本，在系统设置中搜索「翻译语言」，确认已下载英语和简体中文。首次下载语言包需要联网。折页只使用已安装的 [Apple 本机翻译](https://developer.apple.com/documentation/Translation/TranslationSession)，没有云端翻译选项。
2. 导入英文书，点 **英文译中文**。折页会显示进度，可以取消。机译可能误解专名和术语，建议先看几段预览。
3. 译完后决定是否勾选 **附英文原文**。不勾选时只排中文译文，勾选后每段译文下方附上对应的英文。切换时无需重译。想回到未翻译的版本，点 **恢复英文原文**。

![同一段英文经本机翻译后，左图只排中文，右图在每段中文后显示英文原文](docs/images/formats-zh.png)

**在导出前选好格式。** Apple 图书里的明暗主题可以随时切换，已导出的 EPUB 不能在纯中文与中英对照之间切换。想保留两种排版，可分别导出并在书名里标明版本。两个文件的阅读进度独立。

<details>
<summary>已有 EPUB 能转换吗？</summary>

在书架上右键点封面，选 **繁简转换或英译中 · 纯文字副本**。原件保留，副本会重新排版，不保留原图和脚注跳转。仅适用于可提取文字的 EPUB，不处理含加密资源或数字签名的书。PDF 中只保留为图片的页面也不会翻译。

</details>

## 从下载的《孫子兵法》到 iPhone 夜读

适用于 Apple 芯片 Mac，macOS 14 或更新版本。解压 `Zheye-macOS-arm64.zip` 后打开「折页」。应用使用临时签名，未经 Apple 公证。若系统阻止打开，可[从源码构建](#从源码构建)。默认中文，点书架顶部的 **English** 可切换界面语言。

### 1　打开 PDF，看看原来有多小

以下步骤演示保留繁体原文的排版。在 Mac 下载上面的繁体 PDF，在手机上按屏幕宽度看第 1 页。找到「始計第一」，注意金框里的文字。右边是同一本书导出后的正文。两边的手机画面等宽，左边保留整页和页边距，右边的文字会重新换行。

![左为维基文库下载的 PDF 第 1 页，右为折页生成的 EPUB，均显示始計第一](docs/images/compare-zh.png)

本次使用孙武《孫子兵法》的繁体原文。折页 1.17 实际处理了全部 **9 页**。PDF 原页按整页宽度渲染，EPUB 直接取导出的正文和样式，在 WebKit 中以 393 点宽的手机视口排版。金框用于定位段落。手机外框、下载操作、系统投送面板和明暗切换为示意，实际分页以阅读器为准。

### 2　在 Mac 导入同一个文件

从访达把刚下载的 PDF 拖进折页，或点 **导入书籍** 选择它。演示中把下载文件命名为 `孫子兵法.pdf`。文件在本机处理，无需上传。要复现这次对比，请用上面的 PDF，应用内「试读样书」是另一篇用于测试 OCR 的短篇。

![折页本机书架上选中的孫子兵法，显示作者孙武、封面和投送按钮](docs/images/shelf-zh.png)

这份 PDF 有文字层，折页直接提取文字，识别章节，重新组织段落。进度框显示的是正在处理的原书页码。

![实际提取进度，第 4 页和第 7 页，共 9 页](docs/images/scan-zh.png)

### 3　核对书名和重排后的段落

这次解析结果为 **9 页，OCR 0 页，保留原图 0 页**。本例在「中文处理」选择「保留原文」，并核对了书名和作者，折页生成了书架封面。点 **调整排版**，翻到「始計第一」，可以调字号、行距和边距。

<p align="center"><img src="docs/images/review-zh.png" width="540" alt="解析完成，孫子兵法，作者孫武，9 页均直接读取文字"></p>

![折页 Mac 排版预览中实际生成的始計第一正文](docs/images/layout-zh.png)

- 确认书名和中文处理选项后，点 **保存并投送**。
- 看过预览后，点 **生成 EPUB 并投送**。也可以点 **查看导入结果** 返回确认窗口。
- 想稍后发送，选 **保存到书架**，再从书架选中封面，点 **隔空投送**。

<details>
<summary>如果下载的是扫描书呢？</summary>

文字稀少或疑似乱码的页面会触发本机 Vision OCR。也可以勾选「下次导入 PDF 时全书 OCR」重新识别。未能提取有效文字时，折页会尝试保留整页图片。图内文字不能重排，识别后请核对关键内容。

</details>

这次转换识别出了十三篇的篇名，也把个别正文片段误判成标题。目录可用于跳转，引用原文时请核对 PDF。

### 4　从弹出的隔空投送面板选择 iPhone

折页先将书名、作者和封面写入投送副本，再调出 macOS 的隔空投送面板。**选择自己的 iPhone 后才会发送**，无需去访达翻找文件。传过去的是一本 EPUB，原 PDF 留在 Mac 上。

![左边是折页准备投送的界面，右边示意在系统面板里选择自己的 iPhone](docs/images/send-zh.png)

没看到手机时，让两台设备靠近，确认无线局域网、蓝牙和接收设置已开启。若系统投送服务不可用，折页会尝试在访达中选中副本，可从那里点「共享 → 隔空投送」。[查看 Apple 的隔空投送说明](https://support.apple.com/zh-cn/119857)

### 5　在 iPhone 上接收并打开

两台设备登录同一个 Apple 账户时通常会自动接收。若出现接收提示，确认发送设备后点 **接受**。出现应用列表时选 **图书**。若文件保存到了「文件」App，在「最近项目」里找到 `孫子兵法.epub`，长按后选 **共享 → 图书**。看不到「图书」时，可在应用列表中点「更多」。

![接收流程示意。收到 EPUB 后用图书打开，书库中显示孫子兵法及深蓝色封面](docs/images/receive-zh.png)

打开 Apple 图书的「书库」，按 **孫子兵法** 找到同一张深蓝色封面。点开书，从目录跳到「始計第一」，再调大字号看看文字如何换行。书已下载到手机后即可离线读。

### 6　关灯后，切换系统深色模式

在 iPhone 上打开 **设置 → 显示与亮度 → 深色**，也可以打开「自动」按时段切换。回到同一本书，在 Apple 图书跟随设备外观时，正文会随系统切成深底浅字。无需另外投送夜读版，阅读位置仍由同一本书保存。

![始計第一同一段正文的浅色和深色排版示意，章标题之后直接显示文字](docs/images/reading-zh.png)

如果书页仍是浅色，轻点页面，打开阅读菜单里的 **主题与设置**，检查外观是否固定为浅色，改用跟随设备的选项或手动选择深色。具体菜单、底色和分页取决于系统版本与所选主题。[iPhone 深色模式](https://support.apple.com/zh-cn/108350) · [Apple 图书阅读设置](https://support.apple.com/zh-cn/guide/iphone/iphc1af7c57/ios)

## 我们做了哪些工作

| 阅读时遇到的问题 | 折页的处理方式 |
| --- | --- |
| 每行都被当成一段 | 读取文字坐标，结合行宽、缩进和段间距推断段落，尝试接回跨页句子、清理重复页眉页脚。 |
| 同一本书里既有文字页又有扫描页 | 优先用 PDFKit 读取文字。对文字稀少或疑似乱码的页面调用本机 Vision OCR。整页没有可用文字时尽量嵌入原页图。 |
| 一段中文占满整屏 | 可选「长段拆分」，只在完整句子之间划分长段，尽量避开引语和括号。 |
| 有印刷目录却点不动 | 识别常见章节标题和连续小节，匹配原书目录，生成 EPUB 3 导航、兼容目录和书内返回链接。 |
| 白天和晚上要切换不同文件 | 舒读版沿用阅读器的明暗设置。白天和晚上读同一本，进度由阅读器保存。 |
| 书多了，文件名很难认 | 读取书名、作者和内嵌封面。没有封面时在本机生成，也可以自行修改。支持搜索和合并同书版本。 |
| 投送后又变回一串编号 | 从折页投送或打开时，生成一份带书架封面、书名和作者的副本，保留本地原件。 |

**已有 EPUB 可以直接加入书架。** 折页保留外部 EPUB 的正文和版式。

## 一本书，一个阅读位置

**更新旧书**　在折页书架中选中旧版生成的三色书，点「隔空投送」或「用图书打开」。折页只移除投送副本里的配色栏，书架原件保持不变，无需重新解析 PDF。

手机上的旧书不会自动更新。新旧副本的进度和批注不会自动合并，建议先记下章节和位置，保留有批注的旧书。

## 文件留在哪里

- Mac 应用不要求账号或 API 密钥。解析、OCR、封面生成和 EPUB 打包在本机完成。应用沙盒未申请网络客户端或服务器权限，可直接查看 [权限清单](Resources/Local.entitlements)。
- 应用容器的 `Application Support/LocalBooks.noindex` 保存书籍，`Covers.noindex` 保存书目和封面。点书架底部的「在访达中查看」可定位文件。
- 投送副本位于容器的 `Caches/BookDelivery.noindex`，下次启动时尝试清理超过一天的旧副本。这些文件是本地明文，接收方能看到书名、作者和封面。
- 源文件目录、Apple 图书、隔空投送和系统备份有各自的设置。若希望资料仅保存在设备上，请检查这些设置。折页不会替你修改它们。

## 适合什么书

优先处理横排、单栏、以文字为主的中文或英文书籍，以及 UTF-8 TXT。复杂表格、脚注、图文混排、双栏、公式和竖排可能出现丢失或顺序错误。扫描识别也可能读错人名和数字。请保留原件，重要内容以原页为准。

投送功能不改写含加密资源或数字签名的 EPUB。阅读器决定最终字体、分页和主题效果，Mac 上的预览用于估计排版。

## 从源码构建

在 Apple 芯片 Mac 上安装带 macOS 15 SDK 的 Xcode Command Line Tools。项目使用 SwiftUI、AppKit、PDFKit、Vision、Core Text 和系统 zlib，无需下载第三方 Swift 包。

```bash
git clone https://github.com/dhtm6188-dot/Zheye.git
cd Zheye
./build.sh
open "build/折页.app"
```

运行 `./test.sh` 检查混合 PDF、长段拆分、中英文 EPUB、章节导航与 XML。若本机已有 EPUBCheck，可运行 `EPUBCHECK_JAR=/path/to/epubcheck.jar ./test.sh` 做额外验证。

想看实现，可以从 [版面解析](Sources/Parse.swift)、[手机排版](Sources/Paper.swift)、[EPUB 导出](Sources/Ebook.swift) 和 [投送副本](Sources/Delivery.swift) 开始。项目的设计与迭代由作者和 OpenAI Codex 协作完成。

## 演示书目与授权

英文版采用 [Lionel Giles 1910 年英译本](https://commons.wikimedia.org/wiki/File:The_Art_of_War_(Giles,_1910).pdf)，本机机译用来展示排版，不能替代中文原文。

中文原文为孙武《孫子兵法》。演示使用[维基文库贡献者整理的版本](https://zh.wikisource.org/w/index.php?title=孫子兵法&oldid=12193261)及其[修订记录](https://zh.wikisource.org/w/index.php?title=孫子兵法&action=history)。原页添加了对照标记，正文经折页重排。相关演示图文按 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/deed.zh) 分享。英文演示见 [English README](README.en.md)。原站 PDF 可能随修订变化。

## 参与改进

欢迎提交 Issue 或 Pull Request。报告排版问题时，请写明 macOS 版本、文件类型、预期效果和实际表现。优先使用能复现问题的自制短样例，避免上传私人书籍、批注或带有个人信息的截图。

代码和随附示例采用 [MIT 许可证](LICENSE)。读者自行导入的书籍不在此许可范围内。
