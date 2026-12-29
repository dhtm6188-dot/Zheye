<p align="center"><img src="docs/images/icon.png" width="94" alt="Zheye icon"></p>

<h1 align="center">Zheye · 折页</h1>

<p align="center">Turn PDFs and plain text into reflowable EPUBs on your Mac, ready to read on your phone.</p>
<p align="center"><a href="README.md">简体中文</a> · <strong>English</strong>　｜　<a href="https://github.com/dhtm6188-dot/Zheye/releases/latest">Download for Mac</a>　｜　<a href="LICENSE">MIT</a></p>

A 300-page PDF can feel like 300 pictures on a phone. You zoom in, pan across each line, then start over on the next page. Even when you can copy the text, headers interrupt paragraphs and printed line breaks split sentences.

We built Zheye so you can drop a book onto your Mac, check a phone-sized preview, and AirDrop a single EPUB to your iPhone. Open it in Apple Books and keep reading offline.

![Zheye bookshelf with fictional demo titles](docs/images/shelf-en.png)

## Try it with a sample

**Requirements**　An Apple silicon Mac running macOS 14 or later. Zheye starts in Simplified Chinese. Click **English** at the top of the shelf to switch the interface. This changes the controls, not the language of your books.

1. Download `Zheye-macOS-arm64.zip` from [Releases](https://github.com/dhtm6188-dot/Zheye/releases/latest), unzip it and open 折页. The build is ad-hoc signed and has not been notarized by Apple. If macOS blocks it, use the source build instructions below.
2. Choose **Layout → Try sample**. The included original Chinese story, *The Hillside Post Office*, has two text pages and two scanned pages.
3. Confirm the title and author. Choose **Layout** to adjust the type size, line spacing and margins. Use the arrow keys to preview the result.
4. Select **Save to shelf** or **Save & AirDrop**. Choose your iPhone in the system share panel and open the received book in Apple Books. You can also open it on your Mac.

![Layout controls and phone-sized preview](docs/images/layout-en.png)

## How it works

| Reading problem | What Zheye does |
| --- | --- |
| Every printed line becomes a paragraph | Uses text coordinates, line lengths, indentation and spacing to reconstruct paragraphs, join text across pages and remove recurring headers and footers. |
| A PDF mixes digital text and scans | Reads the text layer with PDFKit and runs on-device Vision OCR on sparse or garbled pages. A page with no usable text can fall back to an image. |
| A long Chinese paragraph fills the screen | Optionally splits long paragraphs at sentence boundaries while keeping quotations and parenthesized text intact where possible. |
| Printed contents pages have no links | Detects common chapter and subsection patterns and builds EPUB 3 navigation, a legacy NCX table of contents and in-book links. |
| Day and night editions split reading progress | Packages Paper, Sage and Night palettes in a single EPUB with one copy of the text. |
| Filenames are hard to recognize | Extracts titles, authors and embedded covers, generates missing covers locally and lets you edit, search and group editions. |
| Shared books lose their covers | Prepares a separate copy with the shelf title, author and cover when opening a book or sending it through Zheye. |

**Already have an EPUB?** Add it directly to the shelf. Zheye preserves its layout and does not inject palette controls into imported EPUBs.

## One book, one reading position

In generated EPUBs, palette buttons appear at chapter and subsection headings. Paper follows the reader’s appearance, Sage offers a soft green background, and Night uses charcoal and off-white. Switching palettes changes the styling. Your reading app manages position, bookmarks and annotations.

The embedded script makes no network requests. Where local storage is available, it saves only the book’s palette choice. Some readers override colors, isolate chapters or disable scripts. The text and contents still work, and you can use the reader’s native themes. Zheye cannot merge progress from separate copies you imported earlier.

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
