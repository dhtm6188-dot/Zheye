<p align="center"><img src="docs/images/icon.png" width="54" alt="Zheye icon"></p>

<h1 align="center">Zheye · 折页</h1>

<p align="center">Convert PDFs and text to EPUB on your Mac. AirDrop to iPhone and read offline.</p>
<p align="center"><a href="README.md">简体中文</a> · <strong>English</strong>　｜　<a href="https://github.com/dhtm6188-dot/Zheye/releases/latest">Download for Mac</a>　｜　<a href="LICENSE">MIT</a></p>

![18-second demo of importing a PDF, running on-device OCR, reviewing the cover, sending via AirDrop, opening in Books and switching to Dark Mode. The picker and iPhone screens are illustrations.](docs/images/demo-en.gif)

A PDF that fits a phone screen can be too small to read. Zoom in and you have to pan across every line. Zheye rebuilds paragraphs and creates a reflowable EPUB with adjustable text and a linked table of contents.

Drop a PDF, a scanned book or a UTF-8 text file onto Zheye on your Mac. Preview the type size and line spacing, then AirDrop the EPUB to your iPhone with its title and cover. OCR and layout run on your Mac. Read offline in Apple Books.

**New in 1.16**　The three color buttons are gone from chapter headings. Switch to dark mode in Apple Books and keep reading in the same book. If you have an older three-palette edition on your Zheye shelf, [send it again](#one-book-one-reading-position) to get the new layout.

## From a PDF on your Mac to a book on your iPhone

Follow along with *The Hillside Post Office* (《山里的邮局》), the Chinese story bundled with Zheye. The Mac images show the 1.16 demo shelf and conversion views. The AirDrop device picker, iPhone handoff and reading themes are illustrations. The cover, text and typography come from the sample EPUB.

[Download for Mac](https://github.com/dhtm6188-dot/Zheye/releases/latest) · [View the original PDF](Resources/Sample.pdf) · [Try the EPUB on your phone](https://github.com/dhtm6188-dot/Zheye/releases/download/v1.16.0/Zheye-Sample.epub)

For Apple silicon Macs running macOS 14 or later. Unzip `Zheye-macOS-arm64.zip` and open 折页. The app is ad-hoc signed and has not been notarized by Apple. If macOS blocks it, you can [build from source](#build-from-source). Click **English** at the top of the shelf to switch the interface from Chinese to English.

### 1. Import a book

Click **Import** or drag a PDF or UTF-8 text file from Finder. Zheye reads it locally. To follow this walkthrough without using your own files, choose **Layout → Try sample**.

![Zheye shelf with the Import button at the top right and a plus sign for adding books](docs/images/shelf-en.png)

### 2. Watch the text and scanned pages convert

The first page has a text layer, so the progress dialog shows **Extracting text**. Page two is a scan. Zheye switches to **Local OCR** and uses Vision on your Mac to recognize the words. **2 / 4** means page two of the four-page source PDF.

![The first page uses text extraction and the second triggers on-device OCR](docs/images/scan-en.png)

Leave automatic detection on for most PDFs. If text looks right but copies as gibberish, enable full-document OCR in Layout before importing again. It takes longer and can introduce errors in names or numbers.

### 3. Review the book and choose what happens next

The review window shows the cover, title, author and conversion results. This run had **4 source pages, 2 OCR attempts and 0 image pages**. If a page yields no usable text, Zheye tries to preserve it as an image. Text inside that image will not reflow.

<p align="center"><img src="docs/images/review-en.png" width="540" alt="Review the book details and choose Layout, Save to shelf or Save and AirDrop"></p>

- **Save & AirDrop** creates the default Paper EPUB and opens the system AirDrop picker.
- **Layout** lets you preview the text, choose PingFang or Songti and adjust size, spacing and margins. Click **Build EPUB & AirDrop** when ready.
- **Save to shelf** keeps the book for later. Select its cover, edit the details if needed and click **AirDrop** at the bottom right.

<details>
<summary>See the phone-sized preview on Mac</summary>

![Layout controls beside the reformatted first chapter](docs/images/layout-en.png)

The preview page count is an estimate. Apple Books paginates for your screen, font and reading settings.

</details>

### 4. Select your iPhone in the AirDrop picker

Zheye writes the title, author and cover into a separate EPUB and opens the macOS AirDrop picker. **Select your iPhone to start sending.** You can skip the trip to Finder. The source PDF stays on your Mac.

![Zheye preparing the delivery copy beside an illustration of the device picker](docs/images/send-en.png)

If your phone is missing, bring the devices closer and check Wi-Fi, Bluetooth and AirDrop receiving settings. If the system service is unavailable, Zheye tries to select the EPUB in Finder. Choose **Share → AirDrop** there. [Apple’s AirDrop guide](https://support.apple.com/en-us/119857)

### 5. Receive the EPUB and open it in Books

Devices signed into the same Apple Account usually accept the transfer automatically. If prompted, check the sender and tap **Accept**. Choose **Books** if offered. If the EPUB lands in Files, find `山里的邮局.epub` in **Recents**, touch and hold it and choose **Share → Books**. Check **More** if Books is missing from the app row.

![Illustrated handoff from the received EPUB to Books, preserving the green mountain cover and Chinese title](docs/images/receive-en.png)

In the Books library, look for **山里的邮局** with the same mountain cover. Open the table of contents and jump to the second chapter, “回信地址”. Increase the type size to see the lines wrap. Once downloaded, the book is available offline.

### 6. Switch to Dark Mode at bedtime

On iPhone, go to **Settings → Display & Brightness → Dark**. Choose **Automatic** to switch on a schedule. When Books follows the device appearance, the same passage changes to light text on a dark page. Keep your place without sending a second edition.

![Illustrated light and dark layouts of the same passage, with the text immediately below the heading](docs/images/reading-en.png)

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

Run `./test.sh` for mixed-PDF extraction, Chinese paragraph splitting, Chinese and English EPUBs, navigation and XML checks. If EPUBCheck is installed, use `EPUBCHECK_JAR=/path/to/epubcheck.jar ./test.sh` for additional validation.

Start with [page analysis](Sources/Parse.swift), [phone layout](Sources/Paper.swift), [EPUB generation](Sources/Ebook.swift) and [delivery copies](Sources/Delivery.swift). The author worked with OpenAI Codex to design and build Zheye.

## Contributing

Issues and pull requests are welcome. Include the macOS version, file type, expected behavior and actual result. Please use a small, original example to reproduce layout problems. Keep private books, annotations and identifying screenshots out of public reports.

The code and bundled sample are available under the [MIT license](LICENSE). This license does not cover books you import.
