#include "WordRowGrouping.h"

#include <QHash>
#include <QString>
#include <QVariantMap>

#include <algorithm>

static QString GetRowHeadword(const QVariantMap& Row)
{
    const QVariant TargetWord = Row.value(QStringLiteral("targetWord"));

    return TargetWord.isValid() ? TargetWord.toString() : Row.value(QStringLiteral("word")).toString();
}

static void PickEasierCefrLevel(QVariantMap& Kept, const QVariantMap& Candidate)
{
    const QString CefrLevel = QStringLiteral("cefrLevel");
    const QString CefrEstimated = QStringLiteral("cefrEstimated");

    const QString KeptLevel = Kept.value(CefrLevel).toString();
    const QString CandidateLevel = Candidate.value(CefrLevel).toString();

    if (CandidateLevel.isEmpty())
    {
        return;
    }

    const bool bKeptEstimated = Kept.value(CefrEstimated).toBool();
    const bool bCandidateEstimated = Candidate.value(CefrEstimated).toBool();

    const bool bTakeCandidate = KeptLevel.isEmpty()
        || (bKeptEstimated && !bCandidateEstimated)
        || (bKeptEstimated == bCandidateEstimated && CandidateLevel < KeptLevel);

    if (bTakeCandidate)
    {
        Kept[CefrLevel] = CandidateLevel;
        Kept[CefrEstimated] = bCandidateEstimated;
    }
}

static void MergeRow(QVariantMap& Kept, QVariantMap Row)
{
    const QVariant CandidateRank = Row.value(QStringLiteral("frequencyRank"));
    const QVariant KeptRank = Kept.value(QStringLiteral("frequencyRank"));

    if (CandidateRank.isValid() && (!KeptRank.isValid() || CandidateRank.toInt() < KeptRank.toInt()))
    {
        Kept.swap(Row);
    }

    const QString Stage = QStringLiteral("stage");
    const QString Progress = QStringLiteral("progress");
    const QString Completed = QStringLiteral("completed");
    const QString Translation = QStringLiteral("translation");
    const QString Exact = QStringLiteral("exact");

    Kept[Stage] = std::max(Kept.value(Stage, -1).toInt(), Row.value(Stage, -1).toInt());
    Kept[Progress] = std::max(Kept.value(Progress, 0.0).toDouble(), Row.value(Progress, 0.0).toDouble());
    Kept[Completed] = Kept.value(Completed).toBool() || Row.value(Completed).toBool();
    Kept[Exact] = Kept.value(Exact).toBool() || Row.value(Exact).toBool();
    PickEasierCefrLevel(Kept, Row);

    if (Kept.value(Translation).toString().isEmpty())
    {
        Kept[Translation] = Row.value(Translation);
    }
}

QVariantList GroupRowsByHeadword(const QVariantList& Rows)
{
    QVariantList Result;
    QHash<QString, qsizetype> IndexByHeadword;

    for (const QVariant& Value : Rows)
    {
        const QVariantMap Row = Value.toMap();
        const QString Headword = GetRowHeadword(Row);

        const auto Existing = IndexByHeadword.constFind(Headword);

        if (Existing == IndexByHeadword.constEnd())
        {
            IndexByHeadword.insert(Headword, Result.size());
            Result.append(Row);

            continue;
        }

        QVariantMap Kept = Result[*Existing].toMap();
        MergeRow(Kept, Row);
        Result[*Existing] = Kept;
    }

    return Result;
}
