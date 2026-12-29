<p align="center"><img src="docs/images/icon.png" width="54" alt="Zheye icon"></p>

<h1 align="center">Zheye · 折页</h1>

<p align="center">Reflow PDFs, simplify Traditional Chinese and translate English to Chinese offline on your Mac.</p>
<p align="center"><a href="README.md">简体中文</a> · <strong>English</strong>　｜　<a href="https://github.com/dhtm6188-dot/Zheye/releases/latest">Download for Mac</a>　｜　<a href="LICENSE">MIT</a></p>

![Zheye 1.19.2 HD walkthrough. Compare a PDF with its EPUB, use the compact toolbar to pick one or more books, cancel or undo removal, and send a converted book to iPhone.](docs/images/demo-en.webp)

<p align="center"><a href="https://raw.githubusercontent.com/dhtm6188-dot/Zheye/main/docs/images/demo-en.webp">Full-size animation · 2000 × 1096</a>　·　<a href="https://raw.githubusercontent.com/dhtm6188-dot/Zheye/main/docs/images/demo-en.gif">Smaller GIF</a></p>

**Zheye in 50 seconds.** See how to select books, cancel and undo a removal. Then follow the Chinese and English editions of *The Art of War* from PDF to iPhone. The shelf uses a separate demo library. The phone and system picker are illustrations, and translation is sped up.

## The compact toolbar in 1.19.2

Click **Delete** above the covers. The toolbar shrinks to two actions, **Delete** and **Cancel**. The Delete button stays in the same spot and the covers stay in place.

![The compact toolbar before selection, with one title selected and with two titles selected. The Delete button shows the count.](docs/images/toolbar-en.png)

1. **Enter selection mode.** The first click removes nothing. Delete stays disabled until you select a book.
2. **Click covers.** Click again to deselect, or Shift-click to select a range. The toolbar shows cover thumbnails and titles. The count appears on the Delete button.
3. **Check the count, then click again.** **Delete (1)** or **Delete (2)** moves the checked shelf copies and their metadata to the Mac Trash **without another confirmation dialog**.

**Cancel or undo?** Before removal, click **Cancel** or press Esc to exit without changing your shelf. After removal, click **Undo** beside the shelf heading to restore the whole batch. The banner stays visible for about 12 seconds.

<details>
<summary>See the full shelf and how grouped editions work</summary>

![The shelf with Treasure Island and The Art of War selected](docs/images/delete-en.png)

- Only the checked edition of a grouped book is removed. Turn off **Group editions** to pick individual copies. A search drops hidden books from the selection.
- Source files, Apple Books and other devices keep their own copies. Zheye does not empty the Trash. Delivery caches follow the usual cleanup schedule.
- Exit selection mode to bring back **Edit, Delete, Open in Books and AirDrop** above the covers. Choose **Edit** to change the title, author or cover.

</details>

[English PDF](https://sites.ualberta.ca/~enoch/Readings/The_Art_Of_War.pdf) · [Traditional Chinese PDF](https://zh.wikisource.org/api/rest_v1/page/pdf/%E5%AD%AB%E5%AD%90%E5%85%B5%E6%B3%95) · [Update older books](#one-book-one-reading-position)

## Text conversion and translation

### Translate English offline and choose a reading layout

1. Use macOS 15 or later. In System Settings, search for “Translation Languages” and download English and Simplified Chinese. The initial download requires internet access. Zheye uses [Apple’s on-device translation](https://developer.apple.com/documentation/Translation/TranslationSession) with installed languages only. There is no cloud fallback.
2. Import an English book and choose **Translate to Chinese**. You can follow the progress or cancel. Review names and technical terms against the source.
3. Leave **Include English** off for Chinese text only. Turn it on to place the corresponding English passage after each translated paragraph. Switch between previews without translating again. Choose **Restore English** to return to the original.

![Two real exports of the same passage. Chinese only on the left, Chinese and English paragraphs on the right.](docs/images/formats-en.png)

**Choose before export.** You can switch between light and dark themes in Apple Books, but the EPUB’s language layout is fixed. To keep both, export twice and give each edition a distinct title. Each copy has its own reading position.

### Simplify Chinese while keeping the author’s wording

After importing a PDF or UTF-8 text file, use the **Chinese** menu in Layout or the review window. Character simplification is the default. Zheye remembers your last choice and rebuilds the preview from the original text without repeating OCR.

| Setting | Example |
| --- | --- |
| Keep original | 電腦軟體、網路、滑鼠、計程車 |
| **Simplify characters only (default)** | 电脑软体、网路、滑鼠、计程车 |
| Simplify and adapt regional terms | 电脑软件、网络、鼠标、出租车 |

![The original and simplified versions of the opening of Sun Tzu’s Chinese text, shown at the same width](docs/images/scripts-en.png)

Zheye uses local [OpenCC dictionary data](https://github.com/BYVoid/OpenCC) and a Swift phrase matcher for the text, headings, contents and title. Author names get character conversion only. Check proper nouns against the source. See [third-party notices](Resources/Chinese/NOTICE).

<details>
<summary>Can I convert an existing EPUB?</summary>

Right-click a cover and choose **Convert or translate a text-only copy**. The original stays on your shelf. The new copy omits images, original formatting and footnote links. Signed or encrypted EPUBs are excluded. PDF pages preserved as images cannot be translated.

</details>

## From a downloaded PDF to night reading on iPhone

For Apple silicon Macs running macOS 14 or later. Unzip `Zheye-macOS-arm64.zip` and open 折页. The app is ad-hoc signed and has not been notarized by Apple. If macOS blocks it, you can [build from source](#build-from-source). Click **English** at the top of the shelf to switch the interface from Chinese to English.

### 1. Open the PDF at phone width

This walkthrough keeps the book in English. Download the English PDF linked above. Turn to **page 4 of 66**, the first page of “Laying Plans.” The gold box marks the passage to compare. The two screens below have the same width. The PDF keeps the original page margins and line breaks. The EPUB fits the text to the screen.

![Page 4 of The Art of War beside the same opening lines from the EPUB](docs/images/compare-en.png)

We ran the complete PDF through Zheye. The left screen shows the actual PDF page fitted to the width of the display. The right uses the exported XHTML and stylesheet rendered in WebKit at a 393-point phone width. The phone frame, download and AirDrop controls, and theme switch are illustrations. Pagination varies by reader.

### 2. Import the same file on Mac

Drag the downloaded file from Finder into Zheye or click **Import**. We named the download `The Art of War.pdf`. Processing happens on your Mac. Use the linked PDF to follow along. The built-in **Try sample** button opens a separate Chinese OCR test story.

![The Art of War on the Zheye shelf with its original cover, title and author](docs/images/shelf-en.png)

This PDF has a text layer. Zheye extracts the text and rebuilds paragraphs and chapter navigation. The progress dialog counts pages of the original PDF.

![Extracting text on pages 23 and 45 of the 66-page English PDF](docs/images/scan-en.png)

### 3. Check the title, cover and layout

The actual run reported **66 source pages, 0 OCR attempts and 0 image pages**. We set the title to *The Art of War* and the author to Sun Tzu. The cover comes from the PDF. Click **Layout** and turn to “Laying Plans” to compare the text with the original.

<p align="center"><img src="docs/images/review-en.png" width="540" alt="Conversion results for The Art of War with the title, author and original cover"></p>

![Mac preview of Laying Plans with type size, spacing and margin controls](docs/images/layout-en.png)

- **Save & AirDrop** without translation uses the default Paper layout and opens the system picker.
- After adjusting the layout, click **Build EPUB & AirDrop**. Use **Review** to return to the confirmation window.
- **Save to shelf** keeps the book for later. Select the cover and click **AirDrop** when ready.

<details>
<summary>What if the PDF is a scan?</summary>

Zheye uses on-device Vision OCR when it finds sparse or garbled text. Enable **OCR every PDF page** before importing to force recognition. Pages with no usable text may be kept as images. Image text cannot reflow. Check names and numbers against the source.

</details>

All thirteen chapters appear in the generated contents. Some cover and publisher text also appears as extra entries. Check the PDF before quoting the text.

### 4. Select your iPhone in the AirDrop picker

Zheye writes the title, author and cover into a separate EPUB and opens the macOS AirDrop picker. **Select your iPhone to start sending.** You can skip the trip to Finder. The source PDF stays on your Mac.

![Zheye preparing the delivery copy beside an illustration of the device picker](docs/images/send-en.png)

If your phone is missing, bring the devices closer and check Wi-Fi, Bluetooth and AirDrop receiving settings. If the system service is unavailable, Zheye tries to select the EPUB in Finder. Choose **Share → AirDrop** there. [Apple’s AirDrop guide](https://support.apple.com/en-us/119857)

### 5. Receive the EPUB and open it in Books

Devices signed into the same Apple Account usually accept the transfer automatically. If prompted, check the sender and tap **Accept**. Choose **Books** if offered. If the EPUB lands in Files, find `The Art of War.epub` in **Recents**, touch and hold it and choose **Share → Books**. Check **More** if Books is missing from the app row.

![Illustrated handoff from the received EPUB to Books, preserving the purple cover and English title](docs/images/receive-en.png)

In the Books library, look for **The Art of War** with the purple cover. Open the table of contents and jump to “Laying Plans”. Increase the type size to see the lines wrap. Once downloaded, the book is available offline.

### 6. Switch to Dark Mode at bedtime

On iPhone, go to **Settings → Display & Brightness → Dark**. Choose **Automatic** to switch on a schedule. When Books follows the device appearance, the same passage changes to light text on a dark page. Keep your place without sending a second edition.

![Illustrated light and dark layouts of the opening of Laying Plans](docs/images/reading-en.png)

Still seeing a light page? Tap the page, open the reading menu and check **Themes & Settings**. Choose the option that follows your device or select a dark appearance manually. The controls, colors and page breaks depend on your iOS version and theme. [iPhone Dark Mode](https://support.apple.com/en-us/108350) · [Reading settings in Books](https://support.apple.com/guide/iphone/iphc1af7c57/ios)

## How it works

| Reading problem | What Zheye does |
| --- | --- |
| Every printed line becomes a paragraph | Uses text coordinates, line lengths, indentation and spacing to reconstruct paragraphs, join text across pages and remove recurring headers and footers. |
| A PDF mixes digital text and scans | Reads the text layer with PDFKit and runs on-device Vision OCR on sparse or garbled pages. A page with no usable text can fall back to an image. |
| A long Chinese paragraph fills the screen | Optionally splits long paragraphs at sentence boundaries while keeping quotations and parenthesized text intact where possible. |
| Printed contents pages have no links | Detects common chapter and subsection patterns and builds EPUB 3 navigation, a legacy NCX table of contents and in-book links. |
| Separate day and night editions split reading progress | One Paper EPUB follows the reader’s appearance. Switch themes in your reading app and keep your place. |
| Filenames are hard to recognize | Extracts titles, authors and embedded covers, generates missing covers locally and lets you edit, search and group editions. |
| Shared books lose their covers | Prepares a separate copy with the shelf title, author and cover when opening a book or sending it through Zheye. |

**Already have an EPUB?** Add it directly to the shelf. Zheye preserves the layout of imported EPUBs.

## One book, one reading position

**Updating an older book**　Select a three-palette edition created by Zheye on your shelf. Click **AirDrop** or **Open in Books**. Zheye removes the controls from the new copy and leaves the original intact. You can skip importing the PDF again.

Books already on your phone do not update automatically. Progress and annotations do not merge across copies. Note your place and keep the old book if it contains annotations.

## Where the files go

- The Mac app requires no account or API key. PDF parsing, OCR, cover generation and EPUB packaging run locally. The [sandbox entitlements](Resources/Local.entitlements) request no network client or server access.
- Books live in `Application Support/LocalBooks.noindex` inside the app container. The adjacent `Covers.noindex` holds local metadata and covers. **Show in Finder** opens the shelf folder.
- Prepared copies live in `Caches/BookDelivery.noindex`. At launch, Zheye tries to remove old copies after a day. The files are not independently encrypted. Recipients can see the title, author and cover.
- Your source folder, Apple Books, AirDrop and device backups have their own settings. Check them if you want to keep your collection on your devices. Zheye does not change those settings.

## Limits

Best for single-column, horizontally set Chinese or English prose and UTF-8 text. Tables, footnotes, illustrations, columns, equations and vertical writing can be lost or reordered. OCR may misread names and numbers. Keep the original and check important passages.

Zheye will not rewrite EPUBs with encrypted resources or digital signatures for sharing. The phone preview is an estimate. Your reader controls final pagination, fonts and theme behavior.

## Build from source

Use an Apple silicon Mac with Xcode Command Line Tools and a macOS 15 SDK. Zheye uses SwiftUI, AppKit, PDFKit, Vision, Core Text and system zlib. No third-party Swift packages are needed.

```bash
git clone https://github.com/dhtm6188-dot/Zheye.git
cd Zheye
./build.sh
open "build/折页.app"
```

Run `./test-trash.sh` to check removal and restoration on an isolated test shelf. Run `./test.sh` for mixed-PDF extraction, Chinese paragraph splitting, Chinese and English EPUBs, navigation and XML checks. If EPUBCheck is installed, use `EPUBCHECK_JAR=/path/to/epubcheck.jar ./test.sh` for additional validation.

Start with [page analysis](Sources/Parse.swift), [phone layout](Sources/Paper.swift), [EPUB generation](Sources/Ebook.swift) and [delivery copies](Sources/Delivery.swift). The author worked with OpenAI Codex to design and build Zheye.

## Demo source and credits

Sun Tzu, *The Art of War*, translated by Lionel Giles in 1910. We used the 2000 Allandale Online Publishing edition [hosted by the University of Alberta](https://sites.ualberta.ca/~enoch/Readings/The_Art_Of_War.pdf). Page 2 describes the public-domain text and permits free distribution. See the [Wikimedia Commons edition record](https://commons.wikimedia.org/wiki/File:The_Art_of_War_(Giles,_1910).pdf). The comparison highlights the source passage and shows Zheye’s reflow of it. The Traditional Chinese example uses [Wikisource contributors’ text](https://zh.wikisource.org/w/index.php?title=孫子兵法&oldid=12193261) with character conversion and reflow. Related illustrations are shared under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). [Revision history](https://zh.wikisource.org/w/index.php?title=孫子兵法&action=history).

## Contributing

Issues and pull requests are welcome. Include the macOS version, file type, expected behavior and actual result. Please use a small, original example to reproduce layout problems. Keep private books, annotations and identifying screenshots out of public reports.

The code and bundled sample are available under the [MIT license](LICENSE). This license does not cover books you import.
