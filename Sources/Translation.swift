import Foundation
import SwiftUI
import Translation

struct EnglishJob {
  let id = UUID()
  let source: TextSource
  let work: Progress
}

@available(macOS 15.0, *)
enum LocalEnglish {
  static let english = Locale.Language(identifier: "en")
  static let chinese = Locale.Language(identifier: "zh-Hans")
  static let unavailable = Failure(
    tr(
      "请先在系统设置的「通用 → 语言与地区 → 翻译语言」下载英语和简体中文，再回来翻译。折页不会在线翻译。",
      "Download English and Simplified Chinese under System Settings → General → Language & Region → Translation Languages. Zheye does not use online translation."
    ))

  // Send bounded segments, retaining paragraph indices and hard breaks in the book.
  static func chunks(_ text: String) -> [String] {
    var rest = text[...]
    var pieces = [String]()
    while let stop = rest.index(rest.startIndex, offsetBy: 400, limitedBy: rest.endIndex),
      stop < rest.endIndex
    {
      let range = rest[..<stop]
      let split =
        range.lastIndex(where: { ".!?;".contains($0) })
        ?? range.lastIndex(where: { $0.isWhitespace })
      let cut = split.map { rest.index(after: $0) } ?? stop
      pieces.append(String(rest[..<cut]))
      rest = rest[cut...]
    }
    if !rest.isEmpty { pieces.append(String(rest)) }
    return pieces
  }

  static func run(
    _ job: EnglishJob, using session: TranslationSession,
    update: @escaping @Sendable (Int, Int) -> Void
  ) async throws -> TextSource {
    guard await LanguageAvailability().status(from: english, to: chinese) == .installed else {
      throw unavailable
    }
    let input = job.source
    func check() throws {
      if job.work.isCancelled || Task.isCancelled { throw CancellationError() }
    }
    var text = input.book.parts.map { $0.image == nil ? $0.text : "" }
    text.append(input.info.title)
    text.append(input.info.subtitle)
    var output = text.map { _ in "" }
    var pieces: [(Int, String)] = []
    for (index, paragraph) in text.enumerated() {
      try check()
      for part in chunks(paragraph) {
        pieces.append((index, part))
      }
    }
    guard !pieces.isEmpty else { throw Failure(tr("没有可翻译的正文。", "No text to translate.")) }
    let bad = Failure(
      tr(
        "本机翻译没有返回完整译文。已保留原文，请重试。",
        "Incomplete translation. Original retained. Try again."))
    var cache = [String: String]()
    for start in stride(from: 0, to: pieces.count, by: 10) {
      try check()
      let end = min(start + 10, pieces.count)
      var batch = [TranslationSession.Request]()
      var values = [Int: String]()
      for j in start..<end {
        let s = pieces[j].1.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = cache[s] {
          values[j] = existing
        } else if !s.contains(where: { $0.isASCII && $0.isLetter })
          || s.hasPrefix("https://") || s.hasPrefix("http://")
        {
          values[j] = s
        } else {
          batch.append(.init(sourceText: s, clientIdentifier: String(j)))
        }
      }
      if !batch.isEmpty {
        let answers = try await session.translations(from: batch)
        for answer in answers {
          guard let k = answer.clientIdentifier, let j = Int(k), (start..<end).contains(j) else {
            throw bad
          }
          let value = answer.targetText.trimmingCharacters(in: .whitespacesAndNewlines)
          guard !value.isEmpty else { throw bad }
          values[j] = value
          if cache.count < 4000 {
            cache[pieces[j].1.trimmingCharacters(in: .whitespacesAndNewlines)] = value
          }
        }
      }
      try check()
      for j in start..<end {
        guard let value = values[j] else { throw bad }
        let i = pieces[j].0
        if output[i].last?.isASCII == true && value.first?.isASCII == true { output[i] += " " }
        output[i] += value
      }
      update(end, pieces.count)
    }
    var translated = input
    for i in translated.book.parts.indices where translated.book.parts[i].image == nil {
      translated.book.parts[i].text = output[i]
    }
    translated.info.title = output[text.count - 2] + "（机译）"
    translated.info.subtitle = output[text.count - 1]
    translated.info.cover = nil
    translated.book.languageHint = "zh-Hans"
    return translated
  }
}

func pairedBook(_ translation: Manuscript, original: Manuscript) -> Manuscript {
  guard translation.parts.count == original.parts.count else { return translation }
  var result = translation
  result.parts.removeAll()
  for (target, source) in zip(translation.parts, original.parts) {
    result.parts.append(target)
    if source.image == nil && source.text != target.text && !source.text.isEmpty {
      result.parts.append(Para(text: source.text, englishReference: true))
    }
  }
  return result
}

extension Model {
  func setParallel(_ enabled: Bool) {
    guard !working, let converted = translatedText, let raw = originalText else { return }
    includeEnglish = enabled
    manuscript = enabled ? pairedBook(converted, original: raw.book) : converted
    working = true
    reflow(now: true)
  }
  func startEnglish() {
    guard !working, !sending, !importing, ready, let input = originalText else { return }
    guard #available(macOS 15.0, *) else {
      notice = tr("英文翻译需要 macOS 15 或更高版本。", "Translation requires macOS 15 or later.")
      return
    }
    task?.cancel()
    generation += 1
    cancel = Progress(totalUnitCount: 1)
    working = true
    activityName = input.info.title
    stageTitle = tr("英文译中文 · 仅限本机", "English to Chinese · On device")
    message = tr("检查离线语言包", "Checking offline languages")
    value = 0
    let job = EnglishJob(source: input, work: cancel)
    Task { @MainActor in
      let status = await LanguageAvailability().status(
        from: LocalEnglish.english, to: LocalEnglish.chinese)
      if job.work.isCancelled {
        endEnglish(CancellationError())
        return
      }
      guard status == .installed else {
        endEnglish(LocalEnglish.unavailable)
        return
      }
      translationJob = job
    }
  }
  func endEnglish(_ error: Error) {
    translationJob = nil
    working = false
    stageTitle = ""
    message = ""
    notice =
      error is CancellationError || cancel.isCancelled
      ? tr("已取消翻译，原文保留。", "Translation canceled. Original retained.")
      : error.localizedDescription
  }
}

@available(macOS 15.0, *)
struct TranslationWorker: View {
  @ObservedObject var m: Model
  let job: EnglishJob
  var body: some View {
    Color.clear.frame(width: 1, height: 1)
      .translationTask(source: LocalEnglish.english, target: LocalEnglish.chinese) { session in
        do {
          let output = try await LocalEnglish.run(job, using: session) { done, count in
            DispatchQueue.main.async {
              guard m.translationJob?.id == job.id else { return }
              m.value = 0.97 * Double(done) / Double(count)
              m.message = tr("本机机译", "Translating") + "  ·  \(done) / \(count)"
            }
          }
          await MainActor.run {
            guard m.translationJob?.id == job.id else { return }
            if job.work.isCancelled {
              m.endEnglish(CancellationError())
              return
            }
            m.translationJob = nil
            m.translatedText = output.book
            m.includeEnglish = false
            m.manuscript = output.book
            m.details = output.info
            m.name = output.info.title
            m.isTranslation = true
            m.length = 0
            m.reflow(now: true, afterLoad: true)
          }
        } catch {
          await MainActor.run { if m.translationJob?.id == job.id { m.endEnglish(error) } }
        }
      }
  }
}

struct TextOptions: View {
  @ObservedObject var m: Model
  var onEnglish: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 10) {
        Text(tr("中文处理", "Chinese")).font(.system(size: 13, weight: .medium))
        Picker("", selection: Binding(get: { m.chineseMode }, set: { m.setChinese($0) })) {
          ForEach(ChineseMode.allCases, id: \.self) { choice in Text(choice.label).tag(choice) }
        }.labelsHidden().accessibilityLabel(tr("中文处理", "Chinese text"))
          .disabled(m.isTranslation)
      }
      if m.ready && m.englishBook {
        HStack {
          Button(action: onEnglish) {
            Label(
              m.isTranslation
                ? tr("恢复英文原文", "Restore English") : tr("英文译中文", "Translate to Chinese"),
              systemImage: "character.bubble")
          }.buttonStyle(InkLink())
          Spacer()
          if m.isTranslation {
            Toggle(
              tr("附英文原文", "Include English"),
              isOn: Binding(get: { m.includeEnglish }, set: m.setParallel)
            )
            .toggleStyle(InkCheck())
          } else {
            Text(tr("本机机译 · 仅供参考", "On-device machine translation")).foregroundStyle(Ink.muted)
              .font(.caption)
          }
        }
      } else {
        Text(m.chineseMode.example).foregroundStyle(Ink.muted).font(.caption)
      }
    }.disabled(m.working || m.importing || m.sending)
  }
}
