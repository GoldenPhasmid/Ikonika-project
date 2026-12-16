#pragma once

#include "core/FTTypes.h"

#include <QElapsedTimer>
#include <QObject>

#include <functional>
#include <unordered_map>
#include <vector>

class QGuiApplication;

class AppStudyClock : public QObject
{
    Q_OBJECT

public:
    static constexpr int DefaultIdleLimitSeconds = 60;
    static constexpr qint64 RecordIntervalMilliseconds = 60 * 1000;

    static AppStudyClock& Get();

    void Install(QGuiApplication& Application);

    void SetActivity(const void* Key, const QObject* Session, int IdleLimitSeconds);
    void ClearActivity(const void* Key);
    void MarkInput();
    void SetForeground(bool bValue);

    qint64 GetStudyMilliseconds(const QObject* Session) const;

    void Record();

    void SetTimeSourceForTesting(std::function<qint64()> Source);
    void ResetForTesting();

protected:
    bool eventFilter(QObject* Watched, QEvent* Event) override;

private:
    struct FActivity
    {
        const void* Key = nullptr;
        const QObject* Session = nullptr;
        int IdleLimitSeconds = DefaultIdleLimitSeconds;
    };

    AppStudyClock();

    qint64 GetNow() const;
    qint64 GetOpenGap(qint64 Now) const;
    bool IsOnScreen(const QObject* Session) const;
    void Credit();

    std::vector<FActivity> Activities;
    std::unordered_map<const QObject*, qint64> StudiedBySession;
    QElapsedTimer Monotonic;
    std::function<qint64()> TimeSource;
    qint64 LastMark = 0;
    bool bForeground = true;
    qint64 UnrecordedMilliseconds = 0;
    FTDayNumber UnrecordedDay = 0;
};

class AppStudyStopwatch
{
public:
    explicit AppStudyStopwatch(const QObject* InSession);

    void Start();
    void Invalidate();
    bool IsValid() const;
    qint64 GetElapsed() const;

private:
    const QObject* Session = nullptr;
    qint64 Base = 0;
    bool bValid = false;
};
