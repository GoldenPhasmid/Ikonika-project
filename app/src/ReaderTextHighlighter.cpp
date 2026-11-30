#include "ReaderTextHighlighter.h"

#include "ReaderVocabulary.h"

#include "core/FTSchedule.h"

#include <QTextBlock>
#include <QTextCharFormat>

#include <algorithm>

static constexpr double LightPaperShade = 0.26;
static constexpr double DarkPaperShade = 0.32;
static constexpr double LastStageShare = 0.3;

ReaderTextHighlighter::ReaderTextHighlighter(QObject* Parent)
    : QSyntaxHighlighter(Parent)
{
}

QQuickTextDocument* ReaderTextHighlighter::GetTextDocument() const
{
    return TextDocument;
}

void ReaderTextHighlighter::SetTextDocument(QQuickTextDocument* Value)
{
    if (TextDocument == Value)
    {
        return;
    }

    TextDocument = Value;

    setDocument(Value != nullptr ? Value->textDocument() : nullptr);

    emit textDocumentChanged();
}

ReaderVocabulary* ReaderTextHighlighter::GetVocabulary() const
{
    return Vocabulary;
}

void ReaderTextHighlighter::SetVocabulary(ReaderVocabulary* Value)
{
    if (Vocabulary == Value)
    {
        return;
    }

    disconnect(VocabularyConnection);

    Vocabulary = Value;

    if (Value != nullptr)
    {
        VocabularyConnection = connect(Value, &ReaderVocabulary::changed, this, &QSyntaxHighlighter::rehighlight);
    }

    rehighlight();

    emit vocabularyChanged();
}

QColor ReaderTextHighlighter::GetLearningColour() const
{
    return LearningColour;
}

void ReaderTextHighlighter::SetLearningColour(const QColor& Value)
{
    if (LearningColour == Value)
    {
        return;
    }

    LearningColour = Value;

    rehighlight();

    emit learningColourChanged();
}

bool ReaderTextHighlighter::IsDarkPaper() const
{
    return bDarkPaper;
}

void ReaderTextHighlighter::SetDarkPaper(bool bValue)
{
    if (bDarkPaper == bValue)
    {
        return;
    }

    bDarkPaper = bValue;

    rehighlight();

    emit darkPaperChanged();
}

QColor ReaderTextHighlighter::ShadeForStage(int Stage) const
{
    const int LastStage{std::max(GetLastStage(), 1)};
    const double Progress{static_cast<double>(std::clamp(Stage, 0, LastStage)) / LastStage};
    const double Share{1.0 - (1.0 - LastStageShare) * Progress};

    QColor Shade{LearningColour};
    Shade.setAlphaF(static_cast<float>((bDarkPaper ? DarkPaperShade : LightPaperShade) * Share));

    return Shade;
}

int ReaderTextHighlighter::GetSentenceStart() const
{
    return SentenceStart;
}

void ReaderTextHighlighter::SetSentenceStart(int Value)
{
    if (SentenceStart == Value)
    {
        return;
    }

    SentenceStart = Value;

    rehighlight();

    emit sentenceChanged();
}

int ReaderTextHighlighter::GetSentenceEnd() const
{
    return SentenceEnd;
}

void ReaderTextHighlighter::SetSentenceEnd(int Value)
{
    if (SentenceEnd == Value)
    {
        return;
    }

    SentenceEnd = Value;

    rehighlight();

    emit sentenceChanged();
}

QColor ReaderTextHighlighter::GetSentenceColour() const
{
    return SentenceColour;
}

void ReaderTextHighlighter::SetSentenceColour(const QColor& Value)
{
    if (SentenceColour == Value)
    {
        return;
    }

    SentenceColour = Value;

    rehighlight();

    emit sentenceChanged();
}

void ReaderTextHighlighter::highlightBlock(const QString& Text)
{
    const int BlockStart{currentBlock().position()};
    const int SentenceFrom{std::clamp(SentenceStart - BlockStart, 0, static_cast<int>(Text.size()))};
    const int SentenceTo{std::clamp(SentenceEnd - BlockStart, 0, static_cast<int>(Text.size()))};
    const bool bHasSentence{SentenceStart >= 0 && SentenceTo > SentenceFrom};

    if (bHasSentence)
    {
        QTextCharFormat Sentence;
        Sentence.setBackground(SentenceColour);

        setFormat(SentenceFrom, SentenceTo - SentenceFrom, Sentence);
    }

    if (Vocabulary == nullptr || !Vocabulary->IsEnabled())
    {
        return;
    }

    for (const FTVocabularyMark& Mark : Vocabulary->Find(Text))
    {
        const int MarkStart{static_cast<int>(Mark.Start)};
        const int MarkEnd{MarkStart + static_cast<int>(Mark.Length)};

        QTextCharFormat Format;

        if (Mark.bKnown)
        {
            Format.setUnderlineStyle(QTextCharFormat::SingleUnderline);
        }
        else
        {
            Format.setBackground(ShadeForStage(Mark.Stage));
        }

        setFormat(MarkStart, MarkEnd - MarkStart, Format);

        if (!bHasSentence)
        {
            continue;
        }

        const int OverlapStart{std::max(MarkStart, SentenceFrom)};
        const int OverlapEnd{std::min(MarkEnd, SentenceTo)};

        if (OverlapEnd <= OverlapStart)
        {
            continue;
        }

        Format.setBackground(Mark.bKnown ? SentenceColour : LayerColour(ShadeForStage(Mark.Stage), SentenceColour));

        setFormat(OverlapStart, OverlapEnd - OverlapStart, Format);
    }
}

QColor ReaderTextHighlighter::LayerColour(const QColor& Below, const QColor& Above)
{
    const float AboveAlpha{Above.alphaF()};
    const float BelowAlpha{Below.alphaF() * (1.0f - AboveAlpha)};
    const float Alpha{AboveAlpha + BelowAlpha};

    if (Alpha <= 0.0f)
    {
        return QColor{Qt::transparent};
    }

    QColor Layered;
    Layered.setRgbF((Above.redF() * AboveAlpha + Below.redF() * BelowAlpha) / Alpha,
        (Above.greenF() * AboveAlpha + Below.greenF() * BelowAlpha) / Alpha,
        (Above.blueF() * AboveAlpha + Below.blueF() * BelowAlpha) / Alpha,
        Alpha);

    return Layered;
}
