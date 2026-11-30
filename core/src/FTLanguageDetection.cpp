#include "core/FTLanguageDetection.h"

#include "core/FTLog.h"

#include <compact_lang_det.h>

#include <QLocale>

#include <algorithm>
#include <map>

namespace
{
    constexpr size_t SampleWindows{8};
    constexpr size_t WindowBytes{4 * 1024};

    constexpr qsizetype ProseMinimumWords{5};
    constexpr size_t ProseMinimumBytes{1024};

    bool IsProse(const QString& Line)
    {
        static const QString SentenceEnds{QStringLiteral(".!?…»\"”’")};

        return !Line.isEmpty() && SentenceEnds.contains(Line.back())
            && Line.split(QLatin1Char(' '), Qt::SkipEmptyParts).size() >= ProseMinimumWords;
    }

    std::string JoinText(const std::vector<std::string>& Paragraphs)
    {
        std::string Prose;
        std::string Everything;

        for (const std::string& Paragraph : Paragraphs)
        {
            for (const QString& Line : QString::fromStdString(Paragraph).split(QLatin1Char('\n'), Qt::SkipEmptyParts))
            {
                const QString Trimmed{Line.simplified()};
                const std::string Utf8{Trimmed.toStdString() + '\n'};

                if (IsProse(Trimmed))
                {
                    Prose += Utf8;
                }

                Everything += Utf8;
            }
        }

        return Prose.size() < ProseMinimumBytes ? Everything : Prose;
    }

    size_t FindWordStart(const std::string& Text, size_t Position)
    {
        if (Position == 0)
        {
            return 0;
        }

        const size_t Space{Text.find_first_of(" \n", Position)};

        return Space == std::string::npos ? Text.size() : Space + 1;
    }

    size_t FindWordEnd(const std::string& Text, size_t Position)
    {
        if (Position >= Text.size())
        {
            return Text.size();
        }

        const size_t Space{Text.find_last_of(" \n", Position)};

        return Space == std::string::npos ? Position : Space;
    }

    std::vector<std::string> GatherWindows(const std::string& Text)
    {
        if (Text.size() <= SampleWindows * WindowBytes)
        {
            return {Text};
        }

        std::vector<std::string> Windows;
        const size_t Stride{(Text.size() - WindowBytes) / (SampleWindows - 1)};

        for (size_t Index = 0; Index < SampleWindows; ++Index)
        {
            const size_t Start{FindWordStart(Text, Index * Stride)};
            const size_t End{FindWordEnd(Text, std::min(Text.size(), Index * Stride + WindowBytes))};

            if (End > Start)
            {
                Windows.push_back(Text.substr(Start, End - Start));
            }
        }

        return Windows;
    }
}

std::string DetectTextLanguage(const std::vector<std::string>& Paragraphs)
{
    const std::string Text{JoinText(Paragraphs)};

    if (Text.empty())
    {
        return UndeterminedLanguage;
    }

    std::map<CLD2::Language, double> Shares;
    bool bAnyReliable{false};

    for (const std::string& Window : GatherWindows(Text))
    {
        CLD2::Language Languages[3];
        int Percents[3];
        int TextBytes{0};
        bool bReliable{false};

        CLD2::DetectLanguageSummary(Window.data(), static_cast<int>(Window.size()), true, Languages, Percents,
                                    &TextBytes, &bReliable);

        bAnyReliable = bAnyReliable || bReliable;

        for (int Rank = 0; Rank < 3; ++Rank)
        {
            if (Languages[Rank] != CLD2::UNKNOWN_LANGUAGE)
            {
                Shares[Languages[Rank]] += double(TextBytes) * Percents[Rank] / 100.0;
            }
        }
    }

    const auto Leader = std::max_element(Shares.begin(), Shares.end(), [](const auto& Left, const auto& Right)
    {
        return Left.second < Right.second;
    });

    if (!bAnyReliable || Leader == Shares.end())
    {
        qCInfo(LogApp) << "Language detection found no reliable language in" << Text.size() << "bytes";

        return UndeterminedLanguage;
    }

    return NormalizeLanguageTag(CLD2::LanguageCode(Leader->first));
}

std::string NormalizeLanguageTag(const std::string& Tag)
{
    const QString Primary{QString::fromStdString(Tag.substr(0, Tag.find_first_of("-_"))).trimmed().toLower()};
    const QLocale::Language Language{QLocale::codeToLanguage(Primary)};

    if (Primary.isEmpty() || Language == QLocale::AnyLanguage || Language == QLocale::C)
    {
        return UndeterminedLanguage;
    }

    const QString ShortCode{QLocale::languageToCode(Language, QLocale::ISO639Part1)};

    return (ShortCode.isEmpty() ? QLocale::languageToCode(Language) : ShortCode).toStdString();
}
