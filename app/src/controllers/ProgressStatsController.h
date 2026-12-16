#pragma once

#include "core/FTCardRepository.h"
#include "core/FTTypes.h"

#include <QDate>
#include <QObject>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

#include <optional>
#include <vector>

class ProgressStatsController : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("The screens are given their controllers")

    Q_PROPERTY(int streakDays READ GetStreakDays NOTIFY statsChanged)
    Q_PROPERTY(int goalsReached READ GetGoalsReached NOTIFY statsChanged)
    Q_PROPERTY(int studySeconds READ GetStudySeconds NOTIFY statsChanged)
    Q_PROPERTY(int activeVocabulary READ GetActiveVocabulary NOTIFY statsChanged)
    Q_PROPERTY(QVariantList stageCounts READ GetStageCounts NOTIFY statsChanged)
    Q_PROPERTY(int recallPercent READ GetRecallPercent NOTIFY statsChanged)
    Q_PROPERTY(int targetRecallPercent READ GetTargetRecallPercent NOTIFY statsChanged)
    Q_PROPERTY(QDate windowStart READ GetWindowStart NOTIFY statsChanged)
    Q_PROPERTY(QDate firstStudyDate READ GetFirstStudyDate NOTIFY statsChanged)
    Q_PROPERTY(QVariantList days READ GetDays NOTIFY statsChanged)
    Q_PROPERTY(QVariantList weekTotals READ GetWeekTotals NOTIFY statsChanged)
    Q_PROPERTY(bool canShowEarlier READ CanShowEarlier NOTIFY statsChanged)
    Q_PROPERTY(bool canShowLater READ CanShowLater NOTIFY statsChanged)
    Q_PROPERTY(int windowWeeks READ GetWindowWeeks WRITE SetWindowWeeks NOTIFY statsChanged)

public:
    static constexpr int DefaultWindowWeeks = 26;
    static constexpr int RecallDays = 30;

    explicit ProgressStatsController(QObject* Parent = nullptr);

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void showEarlier();
    Q_INVOKABLE void showLater();

    int GetStreakDays() const;
    int GetGoalsReached() const;
    int GetStudySeconds() const;
    int GetActiveVocabulary() const;
    QVariantList GetStageCounts() const;
    int GetRecallPercent() const;
    int GetTargetRecallPercent() const;
    QDate GetWindowStart() const;
    QDate GetFirstStudyDate() const;
    QVariantList GetDays() const;
    QVariantList GetWeekTotals() const;
    bool CanShowEarlier() const;
    bool CanShowLater() const;
    int GetWindowWeeks() const;
    void SetWindowWeeks(int Weeks);

signals:
    void statsChanged();

private:
    void BuildDays();

    FTDayNumber GetFirstWindowStart() const;
    FTDayNumber GetLatestWindowStart() const;

    int WindowWeeks = DefaultWindowWeeks;
    int StreakDays = 0;
    int GoalsReached = 0;
    int StudySeconds = 0;
    int ActiveVocabulary = 0;
    int RecallPercent = -1;
    int TargetRecallPercent = 0;
    FTDayNumber Today = 0;
    FTDayNumber FirstStudyDay = 0;
    FTDayNumber WindowStart = 0;
    std::optional<FTDayNumber> ChosenWindowStart;
    std::vector<FTDailyStats> History;
    QVariantList Days;
    QVariantList StageCounts;
    QVariantList WeekTotals;
};
