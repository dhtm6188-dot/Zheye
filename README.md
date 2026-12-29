<p align="center"><img src="docs/images/icon.png" width="94" alt="折页图标"></p>

<h1 align="center">折页 · Zheye</h1>

<p align="center">在 Mac 上把 PDF 和 TXT 排成一本适合手机阅读的 EPUB。</p>
<p align="center"><strong>简体中文</strong> · <a href="README.en.md">English</a>　｜　<a href="https://github.com/dhtm6188-dot/Zheye/releases/latest">下载 Mac 版</a>　｜　<a href="LICENSE">MIT</a></p>

一本三百页的书，到了手机上，常常变成三百张需要反复放大的纸。即使能复制出文字，页眉也可能混在段落里，一句话会在原书换页的地方断开。

我们做折页，是想把这件事简化到几步。把书拖到 Mac 上，看一眼手机尺寸的预览，选好字号和行距，再隔空投送到 iPhone。路上打开 Apple 图书就能接着读，电脑可以留在家里。

![折页书架，使用自制演示书目](docs/images/shelf-zh.png)

## 五分钟试一本书

**运行环境**　Apple 芯片 Mac，macOS 14 或更新版本。应用默认显示中文，点击书架顶部的 **English** 即可切换英文界面。

1. 从 [Releases](https://github.com/dhtm6188-dot/Zheye/releases/latest) 下载 `Zheye-macOS-arm64.zip`，解压后打开「折页」。发布包使用本机临时签名，未经 Apple 公证。如果 macOS 阻止启动，建议用下方命令从源码构建。
2. 点击 **书籍排版 → 试读样书**。随附的原创短篇《山里的邮局》有 4 页，其中 2 页是扫描图，适合观察识别前后的区别。
3. 在解析结果里确认书名和作者。选 **调整排版**，用左右键翻页预览。遇到混乱的断行、缺字或误识别，可以回到原件核对。
4. 点 **保存到书架**，或者直接 **保存并投送**。在系统面板里选自己的 iPhone，接收后用 Apple 图书打开。也可以在 Mac 上从书架打开阅读。

![书籍排版与手机预览](docs/images/layout-zh.png)

## 我们做了哪些工作

| 阅读时遇到的问题 | 折页的处理方式 |
| --- | --- |
| 每行都被当成一段 | 读取文字坐标，结合行宽、缩进和段间距推断段落，尝试接回跨页句子、清理重复页眉页脚。 |
| 同一本书里既有文字页又有扫描页 | 优先用 PDFKit 读取文字。对文字稀少或疑似乱码的页面调用本机 Vision OCR。整页没有可用文字时尽量嵌入原页图。 |
| 一段中文占满整屏 | 可选「长段拆分」，只在完整句子之间划分长段，尽量避开引语和括号。 |
| 有印刷目录却点不动 | 识别常见章节标题和连续小节，匹配原书目录，生成 EPUB 3 导航、兼容目录和书内返回链接。 |
| 白天和晚上要切换不同文件 | 同一本 EPUB 提供舒读、护眼和夜读三种配色，正文和章节只存一份。 |
| 书多了，文件名很难认 | 读取书名、作者和内嵌封面。没有封面时在本机生成，也可以自行修改。支持搜索和合并同书版本。 |
| 投送后又变回一串编号 | 从折页投送或打开时，生成一份带书架封面、书名和作者的副本，保留本地原件。 |

**已有 EPUB 可以直接加入书架。** 折页保留它的正文和版式，不会自动往外部 EPUB 里添加配色脚本。

## 一本书，一个阅读位置

折页生成的 EPUB 在章首和小节标题下提供配色按钮。舒读跟随阅读器外观，护眼使用淡绿色，夜读使用深灰色。换色只改变样式，书签和阅读位置由阅读器管理。

书内脚本不访问网络；若阅读器允许本地存储，只记录这本书的配色选择。某些阅读器会覆盖底色、隔离章节或禁用脚本。此时仍可阅读正文、使用目录，并通过阅读器自带的主题切换明暗。重复导入产生的旧副本之间不会合并进度。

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

## 参与改进

欢迎提交 Issue 或 Pull Request。报告排版问题时，请写明 macOS 版本、文件类型、预期效果和实际表现。优先使用能复现问题的自制短样例，避免上传私人书籍、批注或带有个人信息的截图。

代码和随附示例采用 [MIT 许可证](LICENSE)。读者自行导入的书籍不在此许可范围内。
