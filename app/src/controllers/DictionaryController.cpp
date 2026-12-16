#include "DictionaryController.h"
#include "core/FTSentenceSplitter.h"

#include "AppCards.h"
#include "AppDatabase.h"
#include "AppDictionary.h"
#include "AppMachineTranslation.h"
#include "AppLocalization.h"
#include "AppSpeech.h"
#include "AppTranslator.h"
#include "AppWebSearch.h"
#include "CefrFormatting.h"
#include "WordRowGrouping.h"

#include "core/FTAnswerComparison.h"
#include "core/FTCard.h"
#include "core/FTCardMeaning.h"
#include "core/FTDatabase.h"
#include "core/FTCardStore.h"
#include "core/FTCardRepository.h"
#include "core/FTDictionaryPackage.h"
#include "core/FTDictionaryRepository.h"
#include "core/FTLog.h"
#include "core/FTSchedule.h"
#include "core/FTSettings.h"
#include "core/FTWordForms.h"

#include <QClipboard>
#include <QElapsedTimer>
#include <QGuiApplication>
#include <QHash>
#include <QMap>
#include <QPointer>
#include <QSet>
#include <QStringList>
#include <QThreadPool>
#include <QUrl>

#include <algorithm>
#include <array>
#include <iterator>
#include <map>
#include <optional>

namespace
{
    struct FLookupLanguage
    {
        std::string TargetLanguage;

        AppLanguageDictionary& GetDictionary() const
        {
            return AppDictionary::Get(TargetLanguage);
        }

        FTCardRepository& GetCards() const
        {
            return AppCards::GetCardRepository(GetDictionary());
        }

        bool IsLearned() const
        {
            return TargetLanguage == FTSettings::Get().GetLanguageRules().TargetLanguage;
        }
    };

    FLookupLanguage MakeLookupLanguage(const QString& Language)
    {
        return FLookupLanguage{Language.isEmpty() ? FTSettings::Get().GetLanguageRules().TargetLanguage
                                                  : Language.toStdString()};
    }

    const QChar Apostrophe{QLatin1Char('\'')};
    const QChar Hyphen{QLatin1Char('-')};

    struct FElisionRules
    {
        QString RestoredVowel;
        QHash<QString, QStringList> RestoredWords;
        QSet<QString> EuphonicParts;
    };

    const FElisionRules& GetElisionRules(const QString& Language)
    {
        static const QHash<QString, FElisionRules> Rules = {
            {QStringLiteral("fr"),
             FElisionRules{
                 QStringLiteral("e"),
                 {{QStringLiteral("l"), {QStringLiteral("le"), QStringLiteral("la")}},
                  {QStringLiteral("s"), {QStringLiteral("se"), QStringLiteral("si")}}},
                 {QStringLiteral("t")}}}
        };

        static const FElisionRules None;

        const auto Found = Rules.constFind(Language);

        return Found != Rules.constEnd() ? *Found : None;
    }

    QString NormaliseApostrophes(const QString& Text)
    {
        QString Normalised = Text;
        Normalised.replace(QChar(0x2019), Apostrophe);
        Normalised.replace(QChar(0x02BC), Apostrophe);

        return Normalised;
    }

    QString TrimPunctuation(const QString& Text)
    {
        const QString Normalised = NormaliseApostrophes(Text);

        qsizetype First = 0;
        qsizetype Last = Text.size() - 1;

        while (First <= Last && !Text[First].isLetterOrNumber())
        {
            ++First;
        }

        while (Last >= First && !Text[Last].isLetterOrNumber() && Normalised[Last] != Apostrophe)
        {
            --Last;
        }

        return Text.mid(First, Last - First + 1);
    }

    constexpr qsizetype MaximumCliticLength = 2;

    struct FLookupPart
    {
        QStringList Alternatives;
        bool bElided = false;
        bool bClitic = false;
    };

    std::vector<FLookupPart> SplitLookupParts(const QString& Word, const FElisionRules& Rules)
    {
        std::vector<FLookupPart> Parts;

        for (const QString& Piece : NormaliseApostrophes(Word).split(Hyphen, Qt::SkipEmptyParts))
        {
            if (Rules.EuphonicParts.contains(Piece.toLower()))
            {
                continue;
            }

            QStringList Segments = Piece.split(Apostrophe, Qt::SkipEmptyParts);

            for (qsizetype Index = 0; Index < Segments.size(); ++Index)
            {
                const QString Segment = Segments[Index].toLower();
                const bool bElided = Index + 1 < Segments.size() || Piece.endsWith(Apostrophe);

                if (!bElided || Rules.RestoredVowel.isEmpty())
                {
                    Parts.push_back(FLookupPart{{Segments[Index]}, false});

                    continue;
                }

                const auto Restored = Rules.RestoredWords.constFind(Segment);

                Parts.push_back(FLookupPart{Restored != Rules.RestoredWords.constEnd()
                                                ? *Restored
                                                : QStringList{Segment + Rules.RestoredVowel},
                                            true, Segment.size() <= MaximumCliticLength});
            }
        }

        std::stable_partition(Parts.begin(), Parts.end(),
                              [](const FLookupPart& Part) { return !Part.bElided; });

        return Parts;
    }

    bool HasExactMatch(const std::vector<FTDictionarySearchMatch>& Matches)
    {
        return std::any_of(Matches.begin(), Matches.end(),
            [](const FTDictionarySearchMatch& Match) { return Match.bExactMatch; });
    }

    QString FoldSpanishAccents(QString Word)
    {
        const QString Accented = QString::fromUtf8("áéíóú");
        const QString Plain = QStringLiteral("aeiou");

        for (qsizetype Index = 0; Index < Accented.size(); ++Index)
        {
            Word.replace(Accented[Index], Plain[Index]);
        }

        return Word;
    }

    void AppendLookupMatches(const FTDictionaryRepository& Repository, const QString& Word,
                             std::vector<FTDictionarySearchMatch>& Matches, bool bVerbOnly = false)
    {
        for (const FTDictionaryEntry& Entry : Repository.LookUp(Word.toStdString()))
        {
            if (bVerbOnly && Entry.PartOfSpeech != "verb")
            {
                continue;
            }

            if (bVerbOnly && FoldSpanishAccents(QString::fromStdString(Entry.Headword)) != Word
                && std::none_of(Entry.Forms.begin(), Entry.Forms.end(), [&Word](const FTDictionaryForm& Form)
                {
                    return (Form.Mood == 4 || Form.Tense == 5 || Form.Tense == 6)
                        && FoldSpanishAccents(QString::fromStdString(Form.Text)) == Word;
                }))
            {
                continue;
            }

            const bool bDuplicate = std::any_of(Matches.begin(), Matches.end(), [&Entry](const auto& Match)
            {
                return Match.Headword == Entry.Headword && Match.PartOfSpeech == Entry.PartOfSpeech;
            });

            if (bDuplicate)
            {
                continue;
            }

            std::optional<FTDictionarySearchMatch> Match = Repository.LookUpExact(Entry.Headword, Entry.PartOfSpeech);

            if (Match.has_value())
            {
                Match->bExactMatch = true;
                Matches.push_back(std::move(*Match));
            }
        }
    }

    std::vector<FTDictionarySearchMatch> SearchSpanishPronouns(const FTDictionaryRepository& Repository,
                                                              const QString& Word)
    {
        static const QStringList Pronouns{"me", "te", "se", "nos", "os", "lo", "la", "los", "las", "le", "les"};
        static const QStringList FirstPronouns{"me", "te", "se", "nos", "os"};
        static const QStringList LastPronouns{"lo", "la", "los", "las"};
        const QString Lower = Word.toLower();
        QStringList Suffixes;

        for (const QString& First : FirstPronouns)
        {
            for (const QString& Last : LastPronouns)
            {
                Suffixes.append(First + Last);
            }
        }

        Suffixes.append(Pronouns);
        std::vector<FTDictionarySearchMatch> Matches;

        for (const QString& Suffix : Suffixes)
        {
            if (!Lower.endsWith(Suffix) || Lower.size() <= Suffix.size() + 1)
            {
                continue;
            }

            const QString Stem = FoldSpanishAccents(Lower.chopped(Suffix.size()));
            AppendLookupMatches(Repository, Stem, Matches, true);
        }

        return Matches;
    }

    std::vector<FTDictionarySearchMatch> SearchWord(const FTDictionaryRepository& Repository, const QString& Word,
                                                    const QString& TargetLanguage, int Limit, bool bNativeQuery)
    {
        std::vector<FTDictionarySearchMatch> Matches = Repository.Search(Word.toStdString(), Limit, bNativeQuery);

        if (bNativeQuery || HasExactMatch(Matches))
        {
            return Matches;
        }

        const QString Normalised = NormaliseApostrophes(Word);
        const bool bCompound = Normalised.contains(Apostrophe) || Normalised.contains(Hyphen);
        const bool bPhrase = Word.trimmed().contains(QLatin1Char(' '));

        if (bPhrase)
        {
            return Matches;
        }

        std::vector<FTDictionarySearchMatch> PartMatches = TargetLanguage == QStringLiteral("es")
            ? SearchSpanishPronouns(Repository, Word) : std::vector<FTDictionarySearchMatch>{};

        if (bCompound)
        {
            for (const FLookupPart& Part : SplitLookupParts(Word, GetElisionRules(TargetLanguage)))
            {
                if (Part.bClitic)
                {
                    continue;
                }

                for (const QString& Alternative : Part.Alternatives)
                {
                    AppendLookupMatches(Repository, Alternative.toLower(), PartMatches);
                }
            }
        }

        if (PartMatches.empty())
        {
            return Matches;
        }

        qCInfo(LogApp) << "Dictionary search resolved" << Word << "through its parts -" << PartMatches.size()
                       << "matches";

        PartMatches.insert(PartMatches.end(), std::make_move_iterator(Matches.begin()),
                           std::make_move_iterator(Matches.end()));

        if (PartMatches.size() > static_cast<size_t>(Limit))
        {
            PartMatches.resize(static_cast<size_t>(Limit));
        }

        return PartMatches;
    }

    QString FrequencyBucket(const std::optional<int>& Rank)
    {
        if (!Rank.has_value())
        {
            return {};
        }

        static const std::array<std::pair<int, const char*>, 8> Buckets{{
            {100, "TOP 100"}, {500, "TOP 500"}, {1000, "TOP 1,000"}, {2000, "TOP 2,000"},
            {5000, "TOP 5,000"}, {10000, "TOP 10,000"}, {20000, "TOP 20,000"}, {50000, "TOP 50,000"}
        }};

        for (const auto& [Ceiling, Label] : Buckets)
        {
            if (*Rank <= Ceiling)
            {
                return QString::fromUtf8(Label);
            }
        }

        return {};
    }

    int VerbColumnIndex(int Person, int Number)
    {
        return (Number - 1) * 3 + (Person - 1);
    }

    bool IsVerbShaped(const std::vector<FTDictionaryForm>& Forms)
    {
        return std::any_of(Forms.begin(), Forms.end(),
            [](const FTDictionaryForm& Form)
            {
                return Form.Mood != 0 || Form.Tense >= 5;
            });
    }

    void AppendUniqueText(std::vector<std::string>& Values, const std::string& Value)
    {
        if (std::find(Values.begin(), Values.end(), Value) == Values.end())
        {
            Values.push_back(Value);
        }
    }

    QString JoinTexts(const std::vector<std::string>& Values)
    {
        QStringList Parts;

        for (const std::string& Value : Values)
        {
            Parts << QString::fromStdString(Value);
        }

        return Parts.join(QStringLiteral(" / "));
    }

    QString MarkEndings(const std::string& TargetLanguage, const std::vector<std::string>& Values,
                        const std::string& Headword, int Mood, int Tense, int CellIndex)
    {
        QStringList Parts;

        for (const std::string& Value : Values)
        {
            const std::string Ending = FindFormEnding(TargetLanguage, Headword, Mood, Tense, CellIndex, Value);
            const QString Stem = QString::fromStdString(Value.substr(0, Value.size() - Ending.size())).toHtmlEscaped();

            Parts << (Ending.empty() ? Stem
                                     : Stem + QStringLiteral("<a href=\"ending\">")
                                           + QString::fromStdString(Ending).toHtmlEscaped() + QStringLiteral("</a>"));
        }

        return Parts.join(QStringLiteral(" / "));
    }

    QStringList ListCues(const std::string& TargetLanguage, const std::string& Kind)
    {
        if (Kind == FormsKindVerb && TargetLanguage == "en")
        {
            return {"I", "you", "he/she/it", "we", "you", "they"};
        }

        QStringList Cues;

        for (const std::string& Cue : ListFormsCues(Kind, TargetLanguage))
        {
            Cues << QString::fromStdString(Cue);
        }

        return Cues;
    }

    constexpr int ImperativeMood = 4;

    QString TrimSentenceEnding(QString Text)
    {
        Text = Text.trimmed();

        while (Text.endsWith(QLatin1Char('.')) || Text.endsWith(QLatin1Char('!')))
        {
            Text.chop(1);
        }

        return Text;
    }

    QString MakeFormQuery(const QString& Form)
    {
        const qsizetype SpaceAt = Form.indexOf(QLatin1Char(' '));
        const qsizetype SlashAt = Form.indexOf(QLatin1Char('/'));

        if (SpaceAt < 0 || SlashAt < 0 || SlashAt > SpaceAt)
        {
            return Form;
        }

        return Form.left(SlashAt) + Form.mid(SpaceAt);
    }

    void AppendUniqueText(QVariantMap& Row, const QString& Key, const QString& Text)
    {
        QStringList Texts = Row.value(Key).toStringList();

        if (!Text.isEmpty() && !Texts.contains(Text))
        {
            Texts.append(Text);
            Row[Key] = Texts;
        }
    }

    void AppendMatchedForms(const std::string& TargetLanguage, QVariantList& MatchedForms,
                            const std::vector<std::string>& CellValues, const QString& SearchText, int Mood,
                            int CellIndex, const QString& Reading, const QString& Cue)
    {
        for (const std::string& Value : CellValues)
        {
            if (QString::fromStdString(Value).compare(SearchText, Qt::CaseInsensitive) != 0)
            {
                continue;
            }

            QString Form = QString::fromStdString(
                Mood == ImperativeMood ? Value : AttachFormsSubject(TargetLanguage, CellIndex, Value));

            if (Form.isEmpty())
            {
                continue;
            }

            Form[0] = Form[0].toUpper();

            const bool bImperative = Mood == ImperativeMood;
            const QString Group = (bImperative ? QStringLiteral("!") : QString{}) + QString::fromStdString(Value).toLower();

            const auto Existing = std::find_if(MatchedForms.begin(), MatchedForms.end(), [&Group](const QVariant& Candidate)
            {
                return Candidate.toMap().value(QStringLiteral("group")).toString() == Group;
            });

            if (Existing != MatchedForms.end())
            {
                QVariantMap Row = Existing->toMap();
                AppendUniqueText(Row, QStringLiteral("readings"), Reading);
                AppendUniqueText(Row, QStringLiteral("cues"), Cue);
                *Existing = Row;

                continue;
            }

            QVariantMap Row;
            Row[QStringLiteral("group")] = Group;
            Row[QStringLiteral("form")] = Form;
            Row[QStringLiteral("query")] = MakeFormQuery(Form);
            Row[QStringLiteral("reading")] = Reading;
            Row[QStringLiteral("imperative")] = bImperative;
            AppendUniqueText(Row, QStringLiteral("readings"), Reading);
            AppendUniqueText(Row, QStringLiteral("cues"), Cue);
            MatchedForms.append(Row);
        }
    }

    QVariantMap BuildVerbForms(const std::string& TargetLanguage, const std::vector<FTDictionaryForm>& Forms,
                               const std::string& Headword, const QString& SearchText)
    {
        std::map<int, std::vector<std::string>> NonfiniteByTense;
        std::map<int, std::map<int, std::array<std::vector<std::string>, 6>>> CellsByMoodTense;

        for (const FTDictionaryForm& Form : Forms)
        {
            if (Form.Mood == 0)
            {
                if (Form.Tense >= 5)
                {
                    AppendUniqueText(NonfiniteByTense[Form.Tense], Form.Text);
                }

                continue;
            }

            if (Form.Person < 1 || Form.Person > 3 || Form.Number < 1 || Form.Number > 2)
            {
                continue;
            }

            std::array<std::vector<std::string>, 6>& Cells =
                CellsByMoodTense[Form.Mood][Form.Tense];

            AppendUniqueText(Cells[VerbColumnIndex(Form.Person, Form.Number)], Form.Text);
        }

        const auto Matches = [&SearchText](const std::vector<std::string>& Values)
        {
            return !SearchText.isEmpty() && std::any_of(Values.begin(), Values.end(), [&SearchText](const std::string& Value)
            {
                return QString::fromStdString(Value).compare(SearchText, Qt::CaseInsensitive) == 0;
            });
        };
        QStringList MatchedReadings;
        QVariantList MatchedForms;
        const QStringList Cues = ListCues(TargetLanguage, FormsKindVerb);
        const QStringList TenseNames{QObject::tr("Present"), QObject::tr("Present"), QObject::tr("Imperfect"),
                                     QObject::tr("Simple past"), QObject::tr("Future")};
        const QStringList NonfiniteNames{"", "", "", "", "", QObject::tr("Infinitive"), QObject::tr("Gerund"),
                                         QObject::tr("Present participle"), QObject::tr("Past participle")};
        QString MatchedKey;
        bool bMatched = false;
        QVariantList Nonfinite;

        for (const auto& [Tense, Texts] : NonfiniteByTense)
        {
            QVariantMap Row;
            Row[QStringLiteral("tense")] = Tense;
            Row[QStringLiteral("text")] = JoinTexts(Texts);
            const bool bRowMatched = Matches(Texts);
            Row[QStringLiteral("matched")] = bRowMatched;
            if (bRowMatched && Tense >= 0 && Tense < NonfiniteNames.size())
            {
                MatchedReadings << NonfiniteNames[Tense];
            }
            bMatched = bMatched || bRowMatched;
            Nonfinite.append(Row);
        }

        const std::vector<FTFormsTenseInfo> TrainedTenses = ListFormsTenseInfos(TargetLanguage);

        struct FDisplayedTense
        {
            int Order = 0;
            int Mood = 0;
            QVariantMap Row;
        };

        std::vector<FDisplayedTense> Displayed;

        for (const auto& [Mood, TenseCells] : CellsByMoodTense)
        {
            for (const auto& [Tense, Cells] : TenseCells)
            {
                const auto Trained = std::find_if(TrainedTenses.begin(), TrainedTenses.end(),
                    [Mood = Mood, Tense = Tense](const FTFormsTenseInfo& Info)
                    {
                        return Info.Mood == Mood && (Info.bCompound ? Tense == FormsCompoundTense : Info.Tense == Tense);
                    });
                const bool bDisplayed = TrainedTenses.empty() || Trained != TrainedTenses.end();

                QVariantList CellTexts;
                QVariantList MarkedTexts;
                QVariantList MatchesByCell;
                bool bTenseMatched = false;

                const QString TenseName = Tense == FormsCompoundTense && Trained != TrainedTenses.end()
                    ? QString::fromStdString(Trained->Label)
                    : Tense >= 0 && Tense < TenseNames.size() ? TenseNames[Tense] : QString{};
                const QString Description = Mood == 3 ? QObject::tr("Present conditional")
                    : Mood == 4 ? QObject::tr("Present imperative")
                    : Mood == 2 ? TenseName + " " + QObject::tr("subjunctive") : TenseName;

                for (int CellIndex = 0; CellIndex < static_cast<int>(Cells.size()); ++CellIndex)
                {
                    const std::vector<std::string>& CellValues = Cells[static_cast<size_t>(CellIndex)];

                    CellTexts.append(JoinTexts(CellValues));
                    const bool bCellMatched = Matches(CellValues);
                    MatchesByCell.append(bCellMatched);
                    bTenseMatched = bTenseMatched || bCellMatched;
                    MarkedTexts.append(MarkEndings(TargetLanguage, CellValues, Headword, Mood, Tense, CellIndex));

                    if (bCellMatched && SearchText.compare(QString::fromStdString(Headword), Qt::CaseInsensitive) != 0)
                    {
                        AppendMatchedForms(TargetLanguage, MatchedForms, CellValues, SearchText, Mood, CellIndex, Description,
                                           CellIndex < Cues.size() ? Cues[CellIndex] : QString{});
                    }
                }

                if (bTenseMatched)
                {
                    QStringList Subjects;
                    for (int Index = 0; Index < MatchesByCell.size(); ++Index)
                    {
                        if (MatchesByCell[Index].toBool() && Index < Cues.size())
                        {
                            Subjects << Cues[Index];
                        }
                    }
                    MatchedReadings << Description + (Subjects.isEmpty() ? QString{} : " · " + Subjects.join(" / "));
                }
                if (bTenseMatched && MatchedKey.isEmpty() && bDisplayed)
                {
                    MatchedKey = QString::number(Mood) + "-" + QString::number(Tense);
                }
                bMatched = bMatched || bTenseMatched;
                QVariantMap TenseRow;
                TenseRow[QStringLiteral("matches")] = MatchesByCell;
                TenseRow[QStringLiteral("matched")] = bTenseMatched;
                TenseRow[QStringLiteral("tense")] = Tense;
                TenseRow[QStringLiteral("cells")] = CellTexts;
                TenseRow[QStringLiteral("marked")] = MarkedTexts;

                if (bDisplayed)
                {
                    TenseRow[QStringLiteral("label")] = TrainedTenses.empty()
                        ? QString{} : QString::fromStdString(Trained->Label);
                    TenseRow[QStringLiteral("name")] = TrainedTenses.empty()
                        ? QString{} : QString::fromStdString(Trained->Name);
                    Displayed.push_back({TrainedTenses.empty() ? static_cast<int>(Displayed.size())
                                                               : static_cast<int>(Trained - TrainedTenses.begin()),
                                         Mood, TenseRow});
                }
            }
        }

        std::stable_sort(Displayed.begin(), Displayed.end(), [](const FDisplayedTense& Left, const FDisplayedTense& Right)
        {
            return Left.Order < Right.Order;
        });

        QVariantList Moods;
        QVariantList MoodTenses;
        int ListedMood = -1;

        const auto CloseMood = [&Moods, &MoodTenses, &ListedMood]()
        {
            if (MoodTenses.isEmpty())
            {
                return;
            }

            QVariantMap MoodRow;
            MoodRow[QStringLiteral("mood")] = ListedMood;
            MoodRow[QStringLiteral("tenses")] = MoodTenses;
            Moods.append(MoodRow);
            MoodTenses.clear();
        };

        for (const FDisplayedTense& Shown : Displayed)
        {
            if (Shown.Mood != ListedMood)
            {
                CloseMood();
                ListedMood = Shown.Mood;
            }

            MoodTenses.append(Shown.Row);
        }

        CloseMood();

        QVariantList PrincipalParts;

        if (TargetLanguage == "en")
        {
            const auto FindNonfinite = [&NonfiniteByTense](int Tense)
            {
                const auto Found = NonfiniteByTense.find(Tense);
                return Found != NonfiniteByTense.end() ? Found->second : std::vector<std::string>{};
            };

            std::vector<std::string> PastTexts;
            const auto IndicativeFound = CellsByMoodTense.find(1);

            if (IndicativeFound != CellsByMoodTense.end())
            {
                const auto PastFound = IndicativeFound->second.find(3);

                if (PastFound != IndicativeFound->second.end())
                {
                    for (const std::vector<std::string>& CellValues : PastFound->second)
                    {
                        for (const std::string& Value : CellValues)
                        {
                            AppendUniqueText(PastTexts, Value);
                        }
                    }
                }
            }

            std::vector<std::string> InfinitiveTexts = FindNonfinite(5);

            if (InfinitiveTexts.empty())
            {
                InfinitiveTexts.push_back(Headword);
            }

            const std::array<std::pair<QString, std::vector<std::string>>, 3> Parts{{
                {QObject::tr("Infinitive"), InfinitiveTexts},
                {QObject::tr("Past simple"), PastTexts},
                {QObject::tr("Past participle"), FindNonfinite(8)}}};

            for (const auto& [Label, Texts] : Parts)
            {
                QVariantMap Part;
                Part[QStringLiteral("label")] = Label;
                Part[QStringLiteral("text")] = JoinTexts(Texts);
                Part[QStringLiteral("matched")] = Matches(Texts);
                PrincipalParts.append(Part);
            }
        }

        QVariantMap Result;
        Result[QStringLiteral("principalParts")] = PrincipalParts;
        Result[QStringLiteral("kind")] = QStringLiteral("verb");
        Result[QStringLiteral("matchedReadings")] = MatchedReadings;
        Result[QStringLiteral("matchedForms")] = MatchedForms;
        Result[QStringLiteral("matchedKey")] = MatchedKey;
        Result[QStringLiteral("matchedText")] = bMatched ? SearchText : QString{};
        Result[QStringLiteral("cues")] = ListCues(TargetLanguage, FormsKindVerb);
        Result[QStringLiteral("language")] = QString::fromStdString(TargetLanguage);
        Result[QStringLiteral("nonfinite")] = Nonfinite;
        Result[QStringLiteral("moods")] = Moods;
        return Result;
    }

    QVariantMap BuildAgreementForms(const std::string& TargetLanguage, const FTDictionaryEntry& Entry)
    {
        const std::string Kind = Entry.PartOfSpeech == FormsKindNoun ? FormsKindNoun : FormsKindAdjective;
        const bool bAgreementWord = Entry.PartOfSpeech == FormsKindNoun || Entry.PartOfSpeech == FormsKindAdjective
            || Entry.PartOfSpeech == "det";
        QVariantMap NoForms;
        NoForms[QStringLiteral("kind")] = QStringLiteral("none");

        if (!bAgreementWord || !SupportsForms(Kind, TargetLanguage))
        {
            return NoForms;
        }

        std::array<std::array<std::vector<std::string>, 2>, 2> Cells;
        std::array<std::vector<std::string>, 2> Unmarked;

        for (const FTDictionaryForm& Form : Entry.Forms)
        {
            if (Form.Number < 1 || Form.Number > 2)
            {
                continue;
            }

            if (Form.Gender == 0)
            {
                AppendUniqueText(Unmarked[Form.Number - 1], Form.Text);
            }
            else if (Form.Gender <= 2)
            {
                AppendUniqueText(Cells[Form.Gender - 1][Form.Number - 1], Form.Text);
            }
        }

        const std::optional<int> HeadwordGender = Entry.Senses.empty() ? std::nullopt : Entry.Senses.front().Gender;
        const bool bFeminineHeadword = GetSingularGender(HeadwordGender) == GenderFeminine;
        std::array<std::vector<std::string>, 2>& HeadwordRow = Cells[bFeminineHeadword ? 1 : 0];

        for (size_t Number = 0; Number < HeadwordRow.size(); ++Number)
        {
            if (HeadwordRow[Number].empty())
            {
                HeadwordRow[Number] = Unmarked[Number];
            }
        }

        std::vector<std::string>& HeadwordCell = HeadwordRow[IsPluralGender(HeadwordGender) ? 1 : 0];

        const bool bHasOtherForms = std::any_of(Cells.begin(), Cells.end(), [&HeadwordCell](const auto& Row)
        {
            return std::any_of(Row.begin(), Row.end(), [&HeadwordCell](const std::vector<std::string>& CellValues)
            {
                return &CellValues != &HeadwordCell && !CellValues.empty();
            });
        });

        if (!bHasOtherForms)
        {
            return NoForms;
        }

        if (HeadwordCell.empty())
        {
            HeadwordCell.push_back(Entry.Headword);
        }

        QVariantList Rows;
        QVariantList MarkedRows;

        for (const std::array<std::vector<std::string>, 2>& Row : Cells)
        {
            QVariantList RowTexts;
            QVariantList MarkedTexts;

            for (const std::vector<std::string>& CellValues : Row)
            {
                RowTexts.append(JoinTexts(CellValues));
                MarkedTexts.append(MarkEndings(TargetLanguage, CellValues, Entry.Headword, 0, 0, -1));
            }

            Rows.append(QVariant::fromValue(RowTexts));
            MarkedRows.append(QVariant::fromValue(MarkedTexts));
        }

        QVariantMap Result;
        Result[QStringLiteral("kind")] = QStringLiteral("agreement");
        Result[QStringLiteral("headword")] = QString::fromStdString(Entry.Headword);
        Result[QStringLiteral("wordKind")] = QString::fromStdString(Kind);
        Result[QStringLiteral("trainable")] = SupportsFormsTraining(FormsTrainingAgreement, TargetLanguage)
            && MakeWordFormsCard(Kind, Entry, TargetLanguage, {}).has_value();
        Result[QStringLiteral("cues")] = ListCues(TargetLanguage, Entry.PartOfSpeech == FormsKindNoun ? FormsKindNoun : FormsKindAdjective);
        Result[QStringLiteral("cells")] = Rows;
        Result[QStringLiteral("marked")] = MarkedRows;
        Result[QStringLiteral("language")] = QString::fromStdString(TargetLanguage);
        return Result;
    }

    QVariantMap BuildForms(const std::string& TargetLanguage, const FTDictionaryEntry& Entry, const QString& SearchText)
    {
        if (Entry.Forms.empty())
        {
            QVariantMap Result;
            Result[QStringLiteral("kind")] = QStringLiteral("none");
            return Result;
        }

        if (!IsVerbShaped(Entry.Forms))
        {
            return BuildAgreementForms(TargetLanguage, Entry);
        }

        QVariantMap Result = BuildVerbForms(TargetLanguage, ListConjugationForms(Entry, TargetLanguage), Entry.Headword,
                                            SearchText);
        QStringList TrainableTenses;

        if (Entry.PartOfSpeech == FormsKindVerb && SupportsFormsTraining(FormsTrainingConjugation, TargetLanguage))
        {
            for (const FTFormsTenseInfo& Tense : ListFormsTenseInfos(TargetLanguage))
            {
                if (MakeFormsCard(FormsKindVerb, Entry, TargetLanguage, {}, Tense.Name).has_value())
                {
                    TrainableTenses << QString::fromStdString(Tense.Name);
                }
            }
        }

        Result[QStringLiteral("headword")] = QString::fromStdString(Entry.Headword);
        Result[QStringLiteral("trainableTenses")] = TrainableTenses;

        return Result;
    }

    QVariantList FindMatchedForms(const std::string& TargetLanguage, const std::vector<FTDictionaryEntry>& Entries,
                                  const std::string& Headword, const QString& SearchText)
    {
        for (const FTDictionaryEntry& Entry : Entries)
        {
            if (Entry.PartOfSpeech != FormsKindVerb || Entry.Headword != Headword || !IsVerbShaped(Entry.Forms))
            {
                continue;
            }

            const QVariantMap Forms = BuildVerbForms(TargetLanguage, ListConjugationForms(Entry, TargetLanguage),
                                                     Entry.Headword, SearchText);

            return Forms.value(QStringLiteral("matchedForms")).toList();
        }

        return {};
    }

    QVariantMap BuildSense(const FTDictionarySense& Sense)
    {
        QVariantMap Result;
        Result[QStringLiteral("gender")] = QString::fromStdString(GetGenderCode(Sense.Gender));
        Result[QStringLiteral("text")] = QString::fromStdString(
            Sense.Definition.empty() ? Sense.Gloss : Sense.Definition);

        QStringList Translations;

        for (const FTDictionaryTranslation& Translation : Sense.Translations)
        {
            Translations << QString::fromStdString(Translation.Text);
        }

        Result[QStringLiteral("translations")] = Translations;

        return Result;
    }

    std::optional<int> ResolveEntryGender(const FTDictionaryEntry& Entry)
    {
        if (Entry.PartOfSpeech != "noun")
        {
            return std::nullopt;
        }

        bool bMasculine{false};
        bool bFeminine{false};
        bool bNeuter{false};
        bool bGendered{false};
        bool bPlural{true};

        for (const FTDictionarySense& Sense : Entry.Senses)
        {
            if (!Sense.Gender.has_value())
            {
                continue;
            }

            bGendered = true;
            bPlural = bPlural && IsPluralGender(Sense.Gender);

            const std::optional<int> Singular = GetSingularGender(Sense.Gender);

            bMasculine = bMasculine || Singular == GenderMasculine || Singular == GenderCommon;
            bFeminine = bFeminine || Singular == GenderFeminine || Singular == GenderCommon;
            bNeuter = bNeuter || Singular == GenderNeuter;
        }

        if (!bGendered)
        {
            return std::nullopt;
        }

        if ((bMasculine && bFeminine) || (bNeuter && (bMasculine || bFeminine)))
        {
            return bPlural ? GenderPluralCommon : GenderCommon;
        }

        if (bMasculine)
        {
            return bPlural ? GenderPluralMasculine : GenderMasculine;
        }

        if (bFeminine)
        {
            return bPlural ? GenderPluralFeminine : GenderFeminine;
        }

        if (bNeuter && !bPlural)
        {
            return GenderNeuter;
        }

        return bPlural ? std::optional<int>{GenderPlural} : std::nullopt;
    }

    QString BuildEntryGender(const FTDictionaryEntry& Entry)
    {
        if (Entry.PartOfSpeech != "noun")
        {
            return {};
        }

        const std::optional<int> Gender = ResolveEntryGender(Entry);

        if (!Gender.has_value())
        {
            return QCoreApplication::translate("DictionaryController", "none");
        }

        return DictionaryController::GetGenderName(Gender);
    }

    QVariantList BuildExamples(const std::vector<FTDictionaryExample>& Examples)
    {
        std::vector<const FTDictionaryExample*> Shortest;
        Shortest.reserve(Examples.size());

        for (const FTDictionaryExample& Example : Examples)
        {
            Shortest.push_back(&Example);
        }

        std::stable_sort(Shortest.begin(), Shortest.end(),
            [](const FTDictionaryExample* Left, const FTDictionaryExample* Right)
            {
                return QString::fromStdString(Left->Text).size()
                    < QString::fromStdString(Right->Text).size();
            });

        const int Wanted = FTSettings::Get().GetDictionaryDisplayRules().ExamplesPerSense;

        if (Wanted >= 0 && Shortest.size() > static_cast<size_t>(Wanted))
        {
            Shortest.resize(static_cast<size_t>(Wanted));
        }

        QVariantList Result;

        for (const FTDictionaryExample* Example : Shortest)
        {
            QVariantMap Row;
            Row[QStringLiteral("text")] = QString::fromStdString(Example->Text);
            Row[QStringLiteral("translation")] = QString::fromStdString(Example->Translation);
            Result.append(Row);
        }

        return Result;
    }

    QStringList BuildDeckNames(const FLookupLanguage& Language, const FTDictionaryEntry& Entry)
    {
        QStringList Names;

        if (Entry.Id == 0)
        {
            return Names;
        }

        for (const std::string& Name :
             Language.GetDictionary().GetRepository().ListDeckNamesForReading(Entry.Headword, Entry.PartOfSpeech))
        {
            Names.append(QString::fromStdString(Name));
        }

        return Names;
    }

    QVariantMap BuildEntry(const FLookupLanguage& Language, const FTDictionaryEntry& Entry, const QString& SearchText)
    {
        QVariantMap Result;
        Result[QStringLiteral("id")] = static_cast<qint64>(Entry.Id);
        Result[QStringLiteral("headword")] = QString::fromStdString(Entry.Headword);
        Result[QStringLiteral("displayHeadword")] = QString::fromStdString(GetDisplayHeadword(
            Entry.Headword, Entry.PartOfSpeech, Language.TargetLanguage));
        Result[QStringLiteral("partOfSpeech")] = QString::fromStdString(Entry.PartOfSpeech);
        Result[QStringLiteral("gender")] = BuildEntryGender(Entry);
        Result[QStringLiteral("headwordGender")] = ResolveEntryGender(Entry).value_or(-1);
        Result[QStringLiteral("phonetic")] = QString::fromStdString(Entry.Phonetic);
        Result[QStringLiteral("frequencyBucket")] = FrequencyBucket(Entry.FrequencyRank);
        Result[QStringLiteral("cefrLevel")] = CefrLetter(Language.GetDictionary().IsReady()
            ? Language.GetDictionary().GetRepository().ResolveCefrLevel(Entry.CefrLevel, Entry.TeachingRank)
            : Entry.CefrLevel);
        Result[QStringLiteral("inDictionary")] = Entry.Id != 0;

        QVariantList Senses;

        for (const FTDictionarySense& Sense : Entry.Senses)
        {
            if (Sense.Definition.empty() && Sense.Gloss.empty())
            {
                continue;
            }

            Senses.append(BuildSense(Sense));
        }

        Result[QStringLiteral("senses")] = Senses;
        Result[QStringLiteral("examples")] = BuildExamples(Entry.Examples);
        Result[QStringLiteral("forms")] = BuildForms(Language.TargetLanguage, Entry, SearchText);

        if (Entry.PartOfSpeech == FormsKindVerb)
        {
            const std::string& VerbLanguage = Language.TargetLanguage;
            const QString Headword = QString::fromStdString(Entry.Headword);
            const QString Ending = Headword.right(2).toLower();
            Result[QStringLiteral("verbEnding")] = QStringList{"er", "ir", "re", "ar"}.contains(Ending) ? "-" + Ending : QString{};
            Result[QStringLiteral("irregular")] = IsIrregularVerb(VerbLanguage, Entry);
            const QString Group = QString::fromStdString(GetVerbGroup(VerbLanguage, Entry));
            Result[QStringLiteral("verbGroup")] = Group;
            const QMap<QString, QString> GroupNames{{"first", QObject::tr("Group 1")},
                {"second", QObject::tr("Group 2")}, {"third", QObject::tr("Group 3")},
                {"irregular", QObject::tr("Irregular")}};
            const QString VerbEnding = VerbLanguage == "it" ? Headword.right(3).toLower() : Ending;
            Result[QStringLiteral("verbGroupLabel")] = GroupNames.value(Group)
                + (Group.isEmpty() || Group == "irregular" ? QString{} : " · -" + VerbEnding);
            const QMap<QString, QString> Languages{{"fr", "french"}, {"es", "spanish"}, {"pt", "portuguese"},
                                                  {"en", "english"}, {"de", "german"}, {"it", "italian"}};
            const QString LanguageName = Languages.value(QString::fromStdString(VerbLanguage));
            if (!LanguageName.isEmpty() && Entry.Id != 0)
            {
                Result[QStringLiteral("conjugationUrl")] = "https://conjugator.reverso.net/conjugation-"
                    + LanguageName + "-verb-" + QString::fromLatin1(QUrl::toPercentEncoding(Headword)) + ".html";
            }
        }

        return Result;
    }

    constexpr int MaximumChipTranslations = 50;

    QVariantList BuildAllTranslations(const FLookupLanguage& Language, const FTDictionaryEntry& Entry,
                                      const QString& Headword)
    {
        QVariantList Merged;
        QHash<QString, int> SeenAt;

        std::vector<std::optional<int>> Genders;

        for (const FTDictionarySense& Sense : Entry.Senses)
        {
            if (std::find(Genders.begin(), Genders.end(), Sense.Gender) == Genders.end())
            {
                Genders.push_back(Sense.Gender);
            }
        }

        if (Genders.empty())
        {
            Genders.push_back(std::nullopt);
        }

        FTDictionaryRepository& Dictionary = Language.GetDictionary().GetRepository();

        for (const std::optional<int>& Gender : Genders)
        {
            const std::vector<FTDictionaryTranslation> Readings = Dictionary.LoadTranslationsForReading(
                Headword.toStdString(), Entry.PartOfSpeech, Gender, MaximumChipTranslations);

            for (const FTDictionaryTranslation& Translation : Readings)
            {
                const QString Text = QString::fromStdString(Translation.Text);
                const QString Key = Text.toLower();

                const bool bHasProbability = Translation.Probability.has_value();
                const double Probability = Translation.Probability.value_or(0.0);

                const auto Existing = SeenAt.constFind(Key);

                if (Existing != SeenAt.constEnd())
                {
                    QVariantMap Kept = Merged[*Existing].toMap();

                    if (bHasProbability
                        && Probability > Kept.value(QStringLiteral("probability")).toDouble())
                    {
                        Kept[QStringLiteral("probability")] = Probability;
                        Kept[QStringLiteral("hasProbability")] = true;
                    }

                    Merged[*Existing] = Kept;

                    continue;
                }

                QVariantMap Row;
                Row[QStringLiteral("text")] = Text;
                Row[QStringLiteral("hasProbability")] = bHasProbability;
                Row[QStringLiteral("probability")] = Probability;

                const std::optional<FTWordTranslationMatch> Match = AppDatabase::Get().IsReady()
                    ? Language.GetCards().FindWordTranslationMatch(
                          Headword.toStdString(), Entry.PartOfSpeech, Translation.Text)
                    : std::nullopt;

                Row[QStringLiteral("learnedStage")] = Match.has_value() ? Match->Stage : -1;
                Row[QStringLiteral("learnedProgress")] = Match.has_value() ? Match->Progress : 0.0;
                Row[QStringLiteral("cardId")] = Match.has_value()
                    ? QString::fromStdString(Match->CardId) : QString();
                Row[QStringLiteral("cardPartOfSpeech")] = Match.has_value()
                    ? QString::fromStdString(Match->PartOfSpeech) : QString();
                Row[QStringLiteral("cardGender")] = Match.has_value() && Match->Gender.has_value()
                    ? *Match->Gender : -1;

                SeenAt.insert(Key, static_cast<int>(Merged.size()));
                Merged.append(Row);
            }

            if (AppDatabase::Get().IsReady())
            {
                const std::vector<std::string> CustomTranslations =
                    Language.GetCards().FindCardTranslationsForReading(
                        Headword.toStdString(), Entry.PartOfSpeech, Gender);

                for (const std::string& CustomText : CustomTranslations)
                {
                    const QString Text = QString::fromStdString(CustomText);
                    const QString Key = Text.toLower();

                    if (SeenAt.contains(Key))
                    {
                        continue;
                    }

                    QVariantMap Row;
                    Row[QStringLiteral("text")] = Text;
                    Row[QStringLiteral("hasProbability")] = false;
                    Row[QStringLiteral("probability")] = 0.0;

                    const std::optional<FTWordTranslationMatch> Match =
                        Language.GetCards().FindWordTranslationMatch(
                            Headword.toStdString(), Entry.PartOfSpeech, CustomText);

                    Row[QStringLiteral("learnedStage")] = Match.has_value() ? Match->Stage : -1;
                    Row[QStringLiteral("learnedProgress")] = Match.has_value() ? Match->Progress : 0.0;
                    Row[QStringLiteral("cardId")] = Match.has_value()
                        ? QString::fromStdString(Match->CardId) : QString();
                    Row[QStringLiteral("cardPartOfSpeech")] = Match.has_value()
                        ? QString::fromStdString(Match->PartOfSpeech) : QString();
                    Row[QStringLiteral("cardGender")] = Match.has_value() && Match->Gender.has_value()
                        ? *Match->Gender : -1;

                    SeenAt.insert(Key, static_cast<int>(Merged.size()));
                    Merged.append(Row);
                }
            }
        }

        double Best = 0.0;

        for (const QVariant& Value : Merged)
        {
            Best = std::max(Best, Value.toMap().value(QStringLiteral("probability")).toDouble());
        }

        for (QVariant& Value : Merged)
        {
            QVariantMap Row = Value.toMap();
            const double Probability = Row.value(QStringLiteral("probability")).toDouble();
            Row[QStringLiteral("relative")] = Best > 0.0 ? Probability / Best : 0.0;
            Value = Row;
        }

        std::stable_sort(Merged.begin(), Merged.end(),
            [](const QVariant& Left, const QVariant& Right)
            {
                const QVariantMap LeftRow = Left.toMap();
                const QVariantMap RightRow = Right.toMap();

                const bool LeftLearned = LeftRow.value(QStringLiteral("learnedStage")).toInt() >= 0;
                const bool RightLearned = RightRow.value(QStringLiteral("learnedStage")).toInt() >= 0;

                if (LeftLearned != RightLearned)
                {
                    return LeftLearned;
                }

                const bool LeftHasProbability = LeftRow.value(QStringLiteral("hasProbability")).toBool();
                const bool RightHasProbability = RightRow.value(QStringLiteral("hasProbability")).toBool();

                if (LeftHasProbability != RightHasProbability)
                {
                    return LeftHasProbability;
                }

                return LeftRow.value(QStringLiteral("probability")).toDouble()
                    > RightRow.value(QStringLiteral("probability")).toDouble();
            });

        return Merged;
    }

    constexpr std::array<std::pair<const char*, const char*>, 13> PartOfSpeechNames{{
        {"noun", QT_TRANSLATE_NOOP("DictionaryController", "Noun")},
        {"verb", QT_TRANSLATE_NOOP("DictionaryController", "Verb")},
        {"adj", QT_TRANSLATE_NOOP("DictionaryController", "Adjective")},
        {"adv", QT_TRANSLATE_NOOP("DictionaryController", "Adverb")},
        {"name", QT_TRANSLATE_NOOP("DictionaryController", "Proper noun")},
        {"intj", QT_TRANSLATE_NOOP("DictionaryController", "Interjection")},
        {"prep", QT_TRANSLATE_NOOP("DictionaryController", "Preposition")},
        {"phrase", QT_TRANSLATE_NOOP("DictionaryController", "Phrase")},
        {"prep_phrase", QT_TRANSLATE_NOOP("DictionaryController", "Prepositional phrase")},
        {"num", QT_TRANSLATE_NOOP("DictionaryController", "Numeral")},
        {"pron", QT_TRANSLATE_NOOP("DictionaryController", "Pronoun")},
        {"conj", QT_TRANSLATE_NOOP("DictionaryController", "Conjunction")},
        {"det", QT_TRANSLATE_NOOP("DictionaryController", "Determiner")}
    }};

    QString PartOfSpeechName(const QString& Code)
    {
        const auto Found = std::find_if(PartOfSpeechNames.begin(), PartOfSpeechNames.end(),
            [&Code](const auto& Name) { return Code == QLatin1String(Name.first); });

        return Found == PartOfSpeechNames.end() ? Code : QCoreApplication::translate("DictionaryController", Found->second);
    }

    QVariantMap BuildPartOfSpeechChoice(const QString& Code)
    {
        QVariantMap Choice;
        Choice[QStringLiteral("value")] = Code;
        Choice[QStringLiteral("label")] = PartOfSpeechName(Code);

        return Choice;
    }

    QVariantList BuildPartsOfSpeech(const QVariantList& Readings, bool bInDictionary, const QString& Requested)
    {
        QVariantList Result;
        QStringList Codes;

        if (bInDictionary)
        {
            for (const QVariant& Reading : Readings)
            {
                Codes << Reading.toMap().value(QStringLiteral("partOfSpeech")).toString();
            }
        }
        else
        {
            for (const auto& Name : PartOfSpeechNames)
            {
                Codes << QString::fromLatin1(Name.first);
            }
        }

        if (!Requested.isEmpty() && !Codes.contains(Requested))
        {
            Codes << Requested;
        }

        for (const QString& Code : Codes)
        {
            Result.append(BuildPartOfSpeechChoice(Code));
        }

        return Result;
    }

    constexpr int CardEntryLimit = 50;

    std::vector<FTCard> LoadHeadwordCards(const FLookupLanguage& Language, const QString& Headword)
    {
        std::vector<FTCard> Result;

        if (!AppDatabase::Get().IsReady())
        {
            return Result;
        }

        const QString Wanted = Headword.trimmed().toLower();

        for (FTCard& Card : Language.GetCards().FindCardsByHeadword(Wanted.toStdString(), CardEntryLimit))
        {
            if (QString::fromStdString(Card.TargetWord).toLower() == Wanted)
            {
                Result.push_back(std::move(Card));
            }
        }

        return Result;
    }

    QVariantList BuildCardRows(const std::vector<FTCard>& Cards, const std::string& PartOfSpeech)
    {
        QVariantList Result;

        for (const FTCard& Card : Cards)
        {
            if (Card.PartOfSpeech != PartOfSpeech && !Card.PartOfSpeech.empty())
            {
                continue;
            }

            QVariantMap Row;
            Row[QStringLiteral("cardId")] = QString::fromStdString(Card.Id);
            Row[QStringLiteral("word")] = QString::fromStdString(Card.TargetWord);
            Row[QStringLiteral("translation")] = QString::fromStdString(Card.Translation);
            Row[QStringLiteral("gender")] = Card.Gender.has_value() ? *Card.Gender : -1;
            Row[QStringLiteral("partOfSpeech")] = QString::fromStdString(Card.PartOfSpeech);
            Row[QStringLiteral("stage")] = Card.LeitnerStage;
            Row[QStringLiteral("progress")] = GetLearningProgress(Card);
            Row[QStringLiteral("completed")] = IsCompleted(Card);
            Result.append(Row);
        }

        return Result;
    }

    std::vector<FTDictionaryEntry> BuildCardEntries(const std::vector<FTCard>& Cards)
    {
        std::vector<FTDictionaryEntry> Result;

        for (const FTCard& Card : Cards)
        {
            auto Existing = std::find_if(Result.begin(), Result.end(),
                [&Card](const FTDictionaryEntry& Entry)
                {
                    return Entry.PartOfSpeech == Card.PartOfSpeech;
                });

            if (Existing == Result.end())
            {
                FTDictionaryEntry Entry;
                Entry.Headword = Result.empty() ? Card.TargetWord : Result.front().Headword;
                Entry.PartOfSpeech = Card.PartOfSpeech;
                Result.push_back(std::move(Entry));
                Existing = std::prev(Result.end());
            }

            FTDictionarySense Sense;
            Sense.Gender = Card.Gender;
            Existing->Senses.push_back(std::move(Sense));
        }

        if (!Result.empty())
        {
            qCInfo(LogApp) << "Dictionary entry built from cards:" << QString::fromStdString(Result.front().Headword)
                           << "readings" << Result.size();
        }

        return Result;
    }

    QVariantList BuildMeanings(const FTDictionaryEntry& Entry, const std::vector<FTCard>& Cards)
    {
        QVariantList Result;

        std::vector<FTDictionarySense> Meanings;

        for (const FTDictionarySense& Sense : Entry.Senses)
        {
            if (!Sense.Gist.empty())
            {
                Meanings.push_back(Sense);
            }
        }

        SortMeaningsByUse(Meanings);

        for (const FTDictionarySense& Sense : Meanings)
        {
            QVariantMap Row = AppCards::MakeMeaningEntry(Sense);

            const auto Card = std::find_if(Cards.begin(), Cards.end(),
                [&Entry, &Sense](const FTCard& Candidate)
                {
                    return Candidate.MeaningGist == Sense.Gist && Candidate.PartOfSpeech == Entry.PartOfSpeech
                        && MeaningFitsGender(Sense, Candidate.Gender);
                });

            const bool bLearned = Card != Cards.end();

            if (bLearned)
            {
                QStringList Translations = Row.value(QStringLiteral("translations")).toStringList();

                for (const std::string& Part : SplitTranslations(Card->Translation))
                {
                    const QString CardTranslation = QString::fromStdString(Part);

                    if (!CardTranslation.isEmpty() && !Translations.contains(CardTranslation, Qt::CaseInsensitive))
                    {
                        Translations.append(CardTranslation);
                    }
                }

                Row[QStringLiteral("translations")] = Translations;
            }

            Row[QStringLiteral("learnedStage")] = bLearned ? Card->LeitnerStage : -1;
            Row[QStringLiteral("learnedProgress")] = bLearned ? GetLearningProgress(*Card) : 0.0;
            Row[QStringLiteral("completed")] = bLearned && IsCompleted(*Card);
            Row[QStringLiteral("cardId")] = bLearned ? QString::fromStdString(Card->Id) : QString();
            Row[QStringLiteral("cardTranslation")] = bLearned ? QString::fromStdString(Card->Translation) : QString();
            Row[QStringLiteral("cardGender")] = bLearned && Card->Gender.has_value() ? *Card->Gender : -1;

            Result.append(Row);
        }

        return Result;
    }

    QVariantList BuildReadings(const FLookupLanguage& Language, const std::vector<FTDictionaryEntry>& Found,
                               const std::string& Headword)
    {
        QVariantList Result;
        QStringList SeenPartsOfSpeech;

        const bool bDatabaseReady = AppDatabase::Get().IsReady();

        for (const FTDictionaryEntry& Candidate : Found)
        {
            const QString PartOfSpeech = QString::fromStdString(Candidate.PartOfSpeech);

            if (Candidate.Headword != Headword || PartOfSpeech.isEmpty() || SeenPartsOfSpeech.contains(PartOfSpeech))
            {
                continue;
            }

            SeenPartsOfSpeech << PartOfSpeech;

            QVariantMap Row;
            Row[QStringLiteral("partOfSpeech")] = PartOfSpeech;
            Row[QStringLiteral("label")] = PartOfSpeechName(PartOfSpeech);
            const std::optional<FTCardProgress> Progress = bDatabaseReady
                ? Language.GetCards().FindWordStage(Headword, Candidate.PartOfSpeech)
                : std::nullopt;

            Row[QStringLiteral("stage")] = Progress.has_value() ? Progress->Stage : -1;
            Row[QStringLiteral("progress")] = Progress.has_value() ? Progress->Progress : 0.0;
            Row[QStringLiteral("completed")] = bDatabaseReady
                && Language.GetCards().IsWordCompleted(Headword, Candidate.PartOfSpeech);

            Result.append(Row);
        }

        return Result;
    }

    QString FindVerbGroup(const FLookupLanguage& Language, const std::string& Headword, const std::string& PartOfSpeech)
    {
        if (Language.IsLearned())
        {
            return AppCards::GetVerbGroup(Headword, PartOfSpeech);
        }

        if (PartOfSpeech != FormsKindVerb || !Language.GetDictionary().IsReady())
        {
            return {};
        }

        for (const FTDictionaryEntry& Entry : Language.GetDictionary().GetRepository().LookUp(Headword))
        {
            if (Entry.PartOfSpeech == FormsKindVerb && Entry.Headword == Headword)
            {
                return QString::fromStdString(GetVerbGroup(Language.TargetLanguage, Entry));
            }
        }

        return {};
    }

    QVariantMap BuildResultRow(const FLookupLanguage& Language, const FTDictionarySearchMatch& Match)
    {
        QVariantMap Row;
        Row[QStringLiteral("word")] = QString::fromStdString(Match.Headword);
        Row[QStringLiteral("displayWord")] = QString::fromStdString(GetDisplayHeadword(
            Match.Headword, Match.PartOfSpeech, Language.TargetLanguage));
        Row[QStringLiteral("verbGroup")] = FindVerbGroup(Language, Match.Headword, Match.PartOfSpeech);
        Row[QStringLiteral("partOfSpeech")] = QString::fromStdString(Match.PartOfSpeech);
        Row[QStringLiteral("partOfSpeechLabel")] = PartOfSpeechName(QString::fromStdString(Match.PartOfSpeech));
        Row[QStringLiteral("translation")] = QString::fromStdString(Match.Translation);
        const std::optional<int> CefrLevel = Language.GetDictionary().IsReady()
            ? Language.GetDictionary().GetRepository().ResolveCefrLevel(Match.CefrLevel, Match.TeachingRank)
            : Match.CefrLevel;
        Row[QStringLiteral("cefrLevel")] = CefrLetter(CefrLevel);
        Row[QStringLiteral("cefrEstimated")] = !Match.CefrLevel.has_value() && CefrLevel.has_value();

        Row[QStringLiteral("exact")] = Match.bExactMatch;

        if (Match.FrequencyRank.has_value())
        {
            Row[QStringLiteral("frequencyRank")] = *Match.FrequencyRank;
        }

        const std::optional<FTCardProgress> Progress = AppDatabase::Get().IsReady()
            ? Language.GetCards().FindWordStage(Match.Headword, Match.PartOfSpeech)
            : std::nullopt;

        Row[QStringLiteral("stage")] = Progress.has_value() ? Progress->Stage : -1;
        Row[QStringLiteral("progress")] = Progress.has_value() ? Progress->Progress : 0.0;
        Row[QStringLiteral("completed")] = AppDatabase::Get().IsReady()
            && Language.GetCards().IsWordCompleted(Match.Headword, Match.PartOfSpeech);

        return Row;
    }

    QString MakeReadingKey(const QString& Word, const QString& PartOfSpeech)
    {
        return Word + QLatin1Char('|') + PartOfSpeech;
    }

    void FlagKnownRows(const FLookupLanguage& Language, QVariantList& Rows)
    {
        if (!AppDatabase::Get().IsReady())
        {
            return;
        }

        QSet<QString> Known;

        for (const FTKnownWord& Word : Language.GetCards().ListKnownWords())
        {
            Known.insert(MakeReadingKey(QString::fromStdString(Word.TargetWord), QString::fromStdString(Word.PartOfSpeech)));
        }

        for (QVariant& Value : Rows)
        {
            QVariantMap Row{Value.toMap()};
            Row[QStringLiteral("known")] = Known.contains(MakeReadingKey(Row.value(QStringLiteral("word")).toString(),
                                                                          Row.value(QStringLiteral("partOfSpeech")).toString()));
            Value = Row;
        }
    }

    QVariantMap BuildCardResultRow(const FLookupLanguage& Language, const FTCard& Card, const std::string& SearchText)
    {
        QVariantMap Row;
        Row[QStringLiteral("word")] = QString::fromStdString(Card.TargetWord);
        Row[QStringLiteral("displayWord")] = QString::fromStdString(GetDisplayHeadword(
            Card.TargetWord, Card.PartOfSpeech, Language.TargetLanguage));
        Row[QStringLiteral("partOfSpeech")] = QString::fromStdString(Card.PartOfSpeech);
        Row[QStringLiteral("translation")] = QString::fromStdString(Card.Translation);
        Row[QStringLiteral("cefrLevel")] = QString();
        Row[QStringLiteral("stage")] = Card.LeitnerStage;
        Row[QStringLiteral("progress")] = GetLearningProgress(Card);
        Row[QStringLiteral("completed")] = IsCompleted(Card);
        Row[QStringLiteral("exact")] = QString::fromStdString(Card.TargetWord).toLower() == QString::fromStdString(SearchText);

        return Row;
    }

    QVariantList AppendCustomCardResults(const FLookupLanguage& Language, QVariantList Rows,
                                         const std::vector<FTDictionarySearchMatch>& Matches,
                                         const std::string& SearchText, int Limit)
    {
        if (!AppDatabase::Get().IsReady())
        {
            return Rows;
        }

        QHash<QString, bool> SeenWords;

        for (const FTDictionarySearchMatch& Match : Matches)
        {
            SeenWords.insert(QString::fromStdString(Match.Headword).toLower(), true);
        }

        for (const FTCard& Card : Language.GetCards().FindCardsByHeadword(SearchText, Limit))
        {
            const QString FoldedWord = QString::fromStdString(Card.TargetWord).toLower();

            if (!SeenWords.contains(FoldedWord))
            {
                SeenWords.insert(FoldedWord, true);
                Rows.append(BuildCardResultRow(Language, Card, SearchText));
            }
        }

        return Rows;
    }

    QVariantList LoadRecentSearchResults(const FLookupLanguage& Language, int Limit)
    {
        QVariantList Rows;

        if (!AppDatabase::Get().IsReady() || !Language.GetDictionary().IsReady())
        {
            return Rows;
        }

        FTDictionaryRepository& Dictionary = Language.GetDictionary().GetRepository();

        for (const FTSearchHistoryEntry& Recent :
             Language.GetCards().LoadRecentSearches(Limit))
        {
            std::string Headword = Recent.Term;
            std::string PartOfSpeech = Recent.PartOfSpeech;

            if (Recent.WordId != 0)
            {
                const std::optional<FTDictionaryEntry> Resolved =
                    Dictionary.LookUpById(Recent.WordId);

                if (Resolved.has_value())
                {
                    Headword = Resolved->Headword;
                    PartOfSpeech = Resolved->PartOfSpeech;
                }
            }

            const std::optional<FTDictionarySearchMatch> Match =
                Dictionary.LookUpExact(Headword, PartOfSpeech);

            if (Match.has_value())
            {
                Rows.append(BuildResultRow(Language, *Match));
            }
        }

        return Rows;
    }
}

QString DictionaryController::GetGenderName(const std::optional<int>& Gender)
{
    if (!Gender.has_value())
    {
        return {};
    }

    switch (*Gender)
    {
    case GenderMasculine:
        return tr("masculine");
    case GenderFeminine:
        return tr("feminine");
    case GenderCommon:
        return tr("mixed");
    case GenderNeuter:
        return tr("neuter");
    case GenderPluralMasculine:
        return tr("masculine plural");
    case GenderPluralFeminine:
        return tr("feminine plural");
    case GenderPluralCommon:
        return tr("mixed plural");
    case GenderPlural:
        return tr("plural");
    default:
        return {};
    }
}

DictionaryController::DictionaryController(QObject* Parent)
    : QObject(Parent)
{
    AppDictionary::Get().Initialise();

    MachinePack = new AppMachineTranslation(std::string(), std::string(), this);

    connect(&AppDictionary::Notifier(), &AppDictionaryNotifier::languagesChanged, this,
            &DictionaryController::languagesChanged);
    connect(&AppDictionary::Notifier(), &AppDictionaryNotifier::languagesChanged, this,
            &DictionaryController::RefreshMachinePack);

    connect(&AppTranslator::Notifier(), &AppTranslatorNotifier::translated, this,
            [this](const QString& Source, const QString& Text)
            {
                if (!FormQueue.isEmpty() && Source == FormQueue.front())
                {
                    FormTranslations[Source] = TrimSentenceEnding(Text);
                    FormQueue.removeFirst();

                    emit translationChanged();

                    RequestNextFormTranslation();

                    return;
                }

                if (Source != TranslationQuery)
                {
                    return;
                }

                MachineTranslation = FormTerm.isEmpty() ? Text : TrimSentenceEnding(Text);
                bTranslating = false;

                emit translationChanged();
            });

    connect(&AppTranslator::Notifier(), &AppTranslatorNotifier::translationProgress, this,
            [this](const QString& Source, const QString& Text)
            {
                if (Source != TranslationQuery || !FormTerm.isEmpty() || !bTranslating)
                {
                    return;
                }

                MachineTranslation = Text;

                emit translationChanged();
            });

    connect(&AppTranslator::Notifier(), &AppTranslatorNotifier::modelsChanged, this,
            [this]()
            {
                RequestNextFormTranslation();

                if ((Results.isEmpty() || !FormTerm.isEmpty()) && MachineTranslation.isEmpty())
                {
                    RequestTranslation();
                }
            });

    RefreshMachinePack();
}

void DictionaryController::RefreshMachinePack()
{
    const std::string Target{MakeLookupLanguage(LookupLanguage).TargetLanguage};
    AppLanguageDictionary& Dictionary{AppDictionary::Get(Target)};
    const std::string Translation{Dictionary.IsReady() ? Dictionary.GetTranslationLanguage() : std::string()};

    MachinePack->SetPair(Target, Translation.empty() ? FTSettings::Get().GetLanguageRules().NativeLanguage
                                                     : Translation);
}

QObject* DictionaryController::GetMachinePack() const
{
    return MachinePack;
}

void DictionaryController::ResetTranslation(const QString& Text)
{
    TranslationQuery = Text;

    if (MachineTranslation.isEmpty() && !bTranslating && FormTerm.isEmpty())
    {
        return;
    }

    FormTerm.clear();
    FormReading.clear();
    MachineTranslation.clear();
    bTranslating = false;

    emit translationChanged();
}

void DictionaryController::RequestTranslation()
{
    RefreshMachinePack();

    const auto [Target, Native] = MachinePack->GetPair();

    if (!AppTranslator::IsEnabled() || TranslationQuery.isEmpty() || !AppTranslator::IsSupportedPair(Target, Native))
    {
        return;
    }

    qCInfo(LogTranslate) << "Translating" << TranslationQuery;

    bTranslating = true;

    emit translationChanged();

    AppTranslator::Translate(TranslationQuery, reinterpret_cast<quintptr>(this), Target, Native);
}

void DictionaryController::translate(const QString& Text)
{
    ResetTranslation(Text.trimmed());
    RequestTranslation();
}

void DictionaryController::RequestFormTranslation(const QString& Form, const QString& Query, const QString& Reading)
{
    FormTerm = Form;
    FormReading = Reading;
    TranslationQuery = Query;

    emit translationChanged();

    RequestTranslation();
}

void DictionaryController::translateForms(const QStringList& Queries)
{
    if (Queries == FormQueries)
    {
        return;
    }

    FormQueries = Queries;
    FormQueue = Queries;
    FormQueue.removeDuplicates();
    FormQueue.removeAll(QString{});
    FormTranslations.clear();

    emit translationChanged();

    RequestNextFormTranslation();
}

void DictionaryController::RequestNextFormTranslation()
{
    RefreshMachinePack();

    const auto [Target, Native] = MachinePack->GetPair();

    if (FormQueue.isEmpty() || !AppTranslator::IsEnabled() || !AppTranslator::IsSupportedPair(Target, Native))
    {
        return;
    }

    qCInfo(LogTranslate) << "Translating form" << FormQueue.front();

    AppTranslator::Translate(FormQueue.front(), reinterpret_cast<quintptr>(this), Target, Native);
}

QVariantMap DictionaryController::GetFormTranslations() const
{
    return FormTranslations;
}

QString DictionaryController::GetMachineTranslation() const
{
    return MachineTranslation;
}

QString DictionaryController::GetFormTerm() const
{
    return FormTerm;
}

QString DictionaryController::GetFormReading() const
{
    return FormReading;
}

bool DictionaryController::IsTranslating() const
{
    return bTranslating;
}

void DictionaryController::search(const QString& Text)
{
    const QString Trimmed = TrimPunctuation(Text.trimmed()).toLower();

    LastSearchText = Text;

    ++PendingGeneration;
    const quint64 Generation = PendingGeneration;

    ResetTranslation(Text.trimmed());

    const FLookupLanguage Lookup{MakeLookupLanguage(LookupLanguage)};

    if (Trimmed.isEmpty())
    {
        Results = GroupRowsByHeadword(LoadRecentSearchResults(Lookup, ResultLimit));

        emit resultsChanged();

        return;
    }

    const FTDictionaryPackage* LookupPackage =
        Lookup.GetDictionary().IsReady() ? Lookup.GetDictionary().GetPackage() : nullptr;

    if (LookupPackage == nullptr)
    {
        Results.clear();

        emit resultsChanged();

        return;
    }

    const std::string DictionaryPath = LookupPackage->FilePath;
    const std::string NativeLanguage = Lookup.GetDictionary().GetRepository().GetNativeLanguage();
    const std::string SearchText = Trimmed.toStdString();
    const QString TargetLanguage = QString::fromStdString(Lookup.TargetLanguage);
    const int Limit = ResultLimit;
    const bool bNativeQuery = bNativeSearch;

    const QPointer<DictionaryController> Guard(this);

    QThreadPool::globalInstance()->start(
        [Guard, Generation, DictionaryPath, NativeLanguage, Trimmed, SearchText, TargetLanguage, Limit, bNativeQuery]()
        {
            QElapsedTimer RepositoryTimer;
            RepositoryTimer.start();

            std::vector<FTDictionarySearchMatch> Matches;
            QVariantList MatchedForms;

            std::optional<FTDatabase> Connection = FTDatabase::OpenReadOnly(DictionaryPath);

            if (Connection.has_value())
            {
                FTDictionaryRepository Repository(*Connection, NativeLanguage);
                Matches = SearchWord(Repository, Trimmed, TargetLanguage, Limit, bNativeQuery);

                const auto ExactMatch = std::find_if(Matches.begin(), Matches.end(), [](const FTDictionarySearchMatch& Match)
                {
                    return Match.bExactMatch;
                });

                if (!bNativeQuery && ExactMatch != Matches.end() && ExactMatch->PartOfSpeech == FormsKindVerb)
                {
                    QStringList FormCandidates{Trimmed};

                    for (const FLookupPart& Part : SplitLookupParts(Trimmed, GetElisionRules(TargetLanguage)))
                    {
                        if (!Part.bClitic)
                        {
                            FormCandidates.append(Part.Alternatives);
                        }
                    }

                    const std::vector<FTDictionaryEntry> VerbEntries = Repository.LookUp(ExactMatch->Headword);

                    for (const QString& Candidate : FormCandidates)
                    {
                        MatchedForms = FindMatchedForms(TargetLanguage.toStdString(), VerbEntries, ExactMatch->Headword,
                                                        Candidate.toLower());

                        if (!MatchedForms.isEmpty())
                        {
                            break;
                        }
                    }
                }
            }

            const qint64 RepositoryMicroseconds = RepositoryTimer.nsecsElapsed() / 1000;

            if (!Guard)
            {
                return;
            }

            QMetaObject::invokeMethod(Guard.data(),
                [Guard, Generation, SearchText, Limit, Matches = std::move(Matches),
                 MatchedForms = std::move(MatchedForms), RepositoryMicroseconds,
                 Lookup = FLookupLanguage{TargetLanguage.toStdString()}]()
                {
                    if (!Guard || Generation != Guard->PendingGeneration)
                    {
                        return;
                    }

                    QElapsedTimer RowTimer;
                    RowTimer.start();

                    Guard->Results.clear();
                    Guard->Results.reserve(static_cast<int>(Matches.size()));

                    for (const FTDictionarySearchMatch& Match : Matches)
                    {
                        Guard->Results.append(BuildResultRow(Lookup, Match));
                    }

                    FlagKnownRows(Lookup, Guard->Results);

                    Guard->Results = AppendCustomCardResults(
                        Lookup, std::move(Guard->Results), Matches, SearchText, Limit);

                    if (!Guard->bSeparatePartsOfSpeech)
                    {
                        Guard->Results = GroupRowsByHeadword(Guard->Results);
                    }

                    const qint64 RowMicroseconds = RowTimer.nsecsElapsed() / 1000;

                    qCDebug(LogApp) << "Dictionary search profile:"
                                    << QString::fromStdString(SearchText)
                                    << "matches" << static_cast<qint64>(Matches.size())
                                    << "| repository" << RepositoryMicroseconds << "us"
                                    << "| stage lookups" << RowMicroseconds << "us"
                                    << "| total" << (RepositoryMicroseconds + RowMicroseconds)
                                    << "us";

                    if (Guard->Results.isEmpty())
                    {
                        emit Guard->resultsChanged();

                        Guard->RequestTranslation();

                        return;
                    }

                    const auto [FormTarget, FormNative] = Guard->MachinePack->GetPair();

                    if (!MatchedForms.isEmpty() && AppTranslator::IsEnabled()
                        && (AppTranslator::IsSupportedPair(FormTarget, FormNative)
                            || AppTranslator::IsPairOffered(FormTarget, FormNative)))
                    {
                        const QVariantMap FirstForm = MatchedForms.front().toMap();

                        Guard->RequestFormTranslation(FirstForm.value(QStringLiteral("form")).toString(),
                                                      FirstForm.value(QStringLiteral("query")).toString(),
                                                      FirstForm.value(QStringLiteral("reading")).toString());
                    }

                    emit Guard->resultsChanged();
                }, Qt::QueuedConnection);
        });
}

bool DictionaryController::markKnown(const QString& Word, const QString& PartOfSpeech)
{
    return ChangeKnown(Word, PartOfSpeech, true);
}

bool DictionaryController::unmarkKnown(const QString& Word, const QString& PartOfSpeech)
{
    return ChangeKnown(Word, PartOfSpeech, false);
}

bool DictionaryController::isMarkedKnown(const QString& Word, const QString& PartOfSpeech) const
{
    if (!AppDatabase::Get().IsReady())
    {
        return false;
    }

    return MakeLookupLanguage(LookupLanguage).GetCards().IsWordTriaged(Word.toStdString(), PartOfSpeech.toStdString(), std::nullopt);
}

bool DictionaryController::ChangeKnown(const QString& Word, const QString& PartOfSpeech, bool bKnown)
{
    if (!AppDatabase::Get().IsReady())
    {
        return false;
    }

    FTCardRepository& Repository{MakeLookupLanguage(LookupLanguage).GetCards()};
    const std::string WordText{Word.toStdString()};
    const std::string PartOfSpeechText{PartOfSpeech.toStdString()};

    if (!(bKnown ? Repository.MarkWordTriaged(WordText, PartOfSpeechText, std::nullopt)
                 : Repository.UnmarkReadingKnown(WordText, PartOfSpeechText)))
    {
        qCWarning(LogApp) << "Dictionary: could not change the known mark of" << Word << PartOfSpeech;

        return false;
    }

    qCInfo(LogApp) << "Dictionary:" << Word << PartOfSpeech << (bKnown ? "marked known" : "no longer marked known");

    for (QVariant& Value : Results)
    {
        QVariantMap Row{Value.toMap()};

        if (Row.value(QStringLiteral("word")).toString() == Word
            && Row.value(QStringLiteral("partOfSpeech")).toString() == PartOfSpeech)
        {
            Row[QStringLiteral("known")] = bKnown;
            Value = Row;
        }
    }

    emit resultsChanged();

    return true;
}

bool DictionaryController::IsSeparatingPartsOfSpeech() const
{
    return bSeparatePartsOfSpeech;
}

void DictionaryController::SetSeparatePartsOfSpeech(bool bInSeparate)
{
    bSeparatePartsOfSpeech = bInSeparate;
}

bool DictionaryController::IsNativeSearch() const
{
    return bNativeSearch;
}

void DictionaryController::SetNativeSearch(bool bInNativeSearch)
{
    if (bNativeSearch == bInNativeSearch)
    {
        return;
    }

    bNativeSearch = bInNativeSearch;

    qCInfo(LogApp) << "Dictionary search language set to" << (bNativeSearch ? "native" : "foreign");

    emit nativeSearchChanged();

    if (!LastSearchText.trimmed().isEmpty())
    {
        search(LastSearchText);
    }
}

QString DictionaryController::GetTargetLanguageCode() const
{
    return QString::fromStdString(MakeLookupLanguage(LookupLanguage).TargetLanguage).toUpper();
}

QString DictionaryController::GetNativeLanguageCode() const
{
    AppLanguageDictionary& Dictionary{MakeLookupLanguage(LookupLanguage).GetDictionary()};

    if (!Dictionary.IsReady())
    {
        return {};
    }

    return QString::fromStdString(Dictionary.GetRepository().GetNativeLanguage()).toUpper();
}

QString DictionaryController::GetLanguage() const
{
    return LookupLanguage;
}

void DictionaryController::SetLanguage(const QString& Value)
{
    if (LookupLanguage == Value)
    {
        return;
    }

    LookupLanguage = Value;

    RefreshMachinePack();

    qCInfo(LogApp) << "Dictionary lookup language set to"
                   << QString::fromStdString(MakeLookupLanguage(LookupLanguage).TargetLanguage);

    emit languagesChanged();

    if (!LastSearchText.trimmed().isEmpty())
    {
        search(LastSearchText);
    }
}

void DictionaryController::recordSearch()
{
    const QString Headword = Entry.value(QStringLiteral("headword")).toString();

    if (Headword.isEmpty() || !AppDatabase::Get().IsReady())
    {
        return;
    }

    const QString PartOfSpeech = Entry.value(QStringLiteral("partOfSpeech")).toString();
    const int64_t WordId = Entry.value(QStringLiteral("id")).toLongLong();

    MakeLookupLanguage(LookupLanguage).GetCards().RecordSearch(Headword.toStdString(), PartOfSpeech.toStdString(),
                                                               WordId);
}

void DictionaryController::clear()
{
    ResetTranslation({});

    LastSearchText.clear();
    Results = GroupRowsByHeadword(LoadRecentSearchResults(MakeLookupLanguage(LookupLanguage), ResultLimit));

    emit resultsChanged();
}

void DictionaryController::openEntry(const QString& Headword, const QString& PartOfSpeech, const QString& SearchText)
{
    Entry.clear();
    AllTranslations.clear();
    Readings.clear();
    Cards.clear();

    bool bInDictionary = false;

    const FLookupLanguage Lookup{MakeLookupLanguage(LookupLanguage)};

    if (Lookup.GetDictionary().IsReady())
    {
        std::vector<FTDictionaryEntry> Found = Lookup.GetDictionary().GetRepository().LookUp(Headword.toStdString());

        std::vector<FTCard> HeadwordCards;

        if (Found.empty())
        {
            HeadwordCards = LoadHeadwordCards(Lookup, Headword);
            Found = BuildCardEntries(HeadwordCards);
        }

        const FTDictionaryEntry* Match = nullptr;

        for (const FTDictionaryEntry& Candidate : Found)
        {
            if (QString::fromStdString(Candidate.PartOfSpeech) == PartOfSpeech)
            {
                Match = &Candidate;
                break;
            }
        }

        if (!Match && !Found.empty())
        {
            Match = &Found.front();

            for (const FTDictionaryEntry& Candidate : Found)
            {
                if (Candidate.Headword == Match->Headword && Candidate.FrequencyRank.has_value()
                    && (!Match->FrequencyRank.has_value() || *Candidate.FrequencyRank < *Match->FrequencyRank))
                {
                    Match = &Candidate;
                }
            }
        }

        if (Match)
        {
            const QString Query = (SearchText.isEmpty() ? Headword : SearchText).trimmed();
            Entry = BuildEntry(Lookup, *Match, Query.compare(QString::fromStdString(Match->Headword), Qt::CaseInsensitive) == 0 ? QString{} : Query);
            AllTranslations = BuildAllTranslations(Lookup, *Match, Headword);
            Readings = BuildReadings(Lookup, Found, Match->Headword);

            if (HeadwordCards.empty())
            {
                HeadwordCards = LoadHeadwordCards(Lookup, QString::fromStdString(Match->Headword));
            }

            Cards = BuildCardRows(HeadwordCards, Match->PartOfSpeech);
            Entry[QStringLiteral("meanings")] = BuildMeanings(*Match, HeadwordCards);
            Entry[QStringLiteral("decks")] = BuildDeckNames(Lookup, *Match);

            bInDictionary = Match->Id != 0
                && QString::fromStdString(Match->Headword).compare(Headword, Qt::CaseInsensitive) == 0;
        }
    }

    PartsOfSpeech = BuildPartsOfSpeech(Readings, bInDictionary, PartOfSpeech);

    emit entryChanged();

}

void DictionaryController::speak(const QString& Word) const
{
    if (Word.isEmpty())
    {
        return;
    }

    const QString Spoken = QString{Word}.replace(QStringLiteral(" / "), QStringLiteral(", "));

    qCInfo(LogSpeech) << "DictionaryController speaks:" << Spoken;

    AppSpeech::Get().Speak(Spoken,QString::fromStdString(MakeLookupLanguage(LookupLanguage).TargetLanguage));
}

void DictionaryController::speakAutomatically(const QString& Word) const
{
    if (AppSpeech::Get().AllowsAutomaticSpeech())
    {
        speak(Word);
    }
}

void DictionaryController::openWebSearch(const QString& Headword) const
{
    AppWebSearch::Open(Headword);
}

QString DictionaryController::sentenceAt(const QString& Text, int Position) const
{
    return FindHintAt(Text, Position, MakeLookupLanguage(LookupLanguage).TargetLanguage);
}

QString DictionaryController::cardHint(const QString& CardId) const
{
    if (!AppDatabase::Get().IsReady())
    {
        return {};
    }

    const auto Card = MakeLookupLanguage(LookupLanguage).GetCards().LoadCard(CardId.toStdString());

    return Card.has_value() ? QString::fromStdString((*Card)->Hint) : QString();
}

QString DictionaryController::cardMeaningGist(const QString& CardId) const
{
    if (!AppDatabase::Get().IsReady())
    {
        return {};
    }

    return AppCards::FindCardMeaningGist(MakeLookupLanguage(LookupLanguage).GetCards(), CardId.toStdString());
}

void DictionaryController::copyToClipboard(const QString& Text) const
{
    if (Text.isEmpty())
    {
        return;
    }

    QGuiApplication::clipboard()->setText(Text);

    qCInfo(LogApp) << "Copied" << Text.size() << "characters to the clipboard";
}

QVariantList DictionaryController::GetResults() const
{
    return Results;
}

QString DictionaryController::GetQuery() const
{
    return LastSearchText;
}

QVariantMap DictionaryController::GetEntry() const
{
    return Entry;
}

QVariantList DictionaryController::GetAllTranslations() const
{
    return AllTranslations;
}

QVariantList DictionaryController::GetReadings() const
{
    return Readings;
}

QVariantList DictionaryController::GetCards() const
{
    return Cards;
}

QVariantList DictionaryController::GetPartsOfSpeech() const
{
    return PartsOfSpeech;
}
