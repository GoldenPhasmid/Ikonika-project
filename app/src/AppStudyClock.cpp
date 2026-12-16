#include "AppStudyClock.h"

#include "AppDatabase.h"

#include "core/FTCardRepository.h"
#include "core/FTLog.h"
#include "core/FTSchema.h"
#include "core/FTSettings.h"

#include <QEvent>
#include <QGuiApplication>

#include <algorithm>

AppStudyClock& AppStudyClock::Get()
{
    static AppStudyClock Instance;

    return Instance;
}

AppStudyClock::AppStudyClock()
{
    Monotonic.start();
}

void AppStudyClock::Install(QGuiApplication& Application)
{
    Application.installEventFilter(this);

    bForeground = Application.applicationState() == Qt::ApplicationActive;
    LastMark = GetNow();

    connect(&Application, &QGuiApplication::applicationStateChanged, this, [this](Qt::ApplicationState State)
    {
        SetForeground(State == Qt::ApplicationActive);
    });

    connect(&Application, &QCoreApplication::aboutToQuit, this, [this]()
    {
        Credit();
        Record();
    });
}

void AppStudyClock::SetActivity(const void* Key, const QObject* Session, int IdleLimitSeconds)
{
    Credit();

    const auto Found = std::find_if(Activities.begin(), Activities.end(),
                                    [Key](const FActivity& Activity) { return Activity.Key == Key; });

    if (Found != Activities.end())
    {
        Found->Session = Session;
        Found->IdleLimitSeconds = IdleLimitSeconds;

        return;
    }

    Activities.push_back({Key, Session, IdleLimitSeconds});

    qCDebug(LogSession) << "Study activity on screen," << Activities.size() << "open";
}

void AppStudyClock::ClearActivity(const void* Key)
{
    const auto Found = std::find_if(Activities.begin(), Activities.end(),
                                    [Key](const FActivity& Activity) { return Activity.Key == Key; });

    if (Found == Activities.end())
    {
        return;
    }

    Credit();
    Activities.erase(Found);

    qCDebug(LogSession) << "Study activity left the screen," << Activities.size() << "open";

    if (Activities.empty())
    {
        Record();
    }
}

void AppStudyClock::MarkInput()
{
    Credit();
}

void AppStudyClock::SetForeground(bool bValue)
{
    if (bForeground == bValue)
    {
        return;
    }

    Credit();
    bForeground = bValue;

    if (!bForeground)
    {
        Record();
    }
}

qint64 AppStudyClock::GetStudyMilliseconds(const QObject* Session) const
{
    const auto Found = StudiedBySession.find(Session);
    const qint64 Credited = Found != StudiedBySession.end() ? Found->second : 0;

    return IsOnScreen(Session) ? Credited + GetOpenGap(GetNow()) : Credited;
}

void AppStudyClock::Record()
{
    const int Seconds = static_cast<int>(UnrecordedMilliseconds / 1000);

    if (Seconds <= 0)
    {
        return;
    }

    if (!AppDatabase::Get().IsReady())
    {
        qCWarning(LogSession) << "No database to record" << Seconds << "s of study time in, keeping it";

        return;
    }

    const int DailyGoal = FTSettings::Get().GetIntensiveLearningRules().GetDailyGoal();

    if (!AppDatabase::Get().GetCardRepository().RecordDailyProgress(UnrecordedDay, 0, 0, DailyGoal, false, Seconds))
    {
        qCWarning(LogSession) << "Failed to record" << Seconds << "s of study time";

        return;
    }

    UnrecordedMilliseconds -= static_cast<qint64>(Seconds) * 1000;

    qCInfo(LogSession) << "Recorded" << Seconds << "s of study time on day" << UnrecordedDay;
}

void AppStudyClock::SetTimeSourceForTesting(std::function<qint64()> Source)
{
    TimeSource = std::move(Source);
    LastMark = GetNow();
}

void AppStudyClock::ResetForTesting()
{
    Activities.clear();
    StudiedBySession.clear();
    TimeSource = nullptr;
    LastMark = GetNow();
    bForeground = true;
    UnrecordedMilliseconds = 0;
    UnrecordedDay = 0;
}

bool AppStudyClock::eventFilter(QObject* Watched, QEvent* Event)
{
    if (!Watched->isWindowType())
    {
        return false;
    }

    switch (Event->type())
    {
    case QEvent::MouseButtonPress:
    case QEvent::KeyPress:
    case QEvent::Wheel:
    case QEvent::TouchBegin:
    case QEvent::TouchUpdate:
        MarkInput();
        break;
    default:
        break;
    }

    return false;
}

qint64 AppStudyClock::GetNow() const
{
    return TimeSource ? TimeSource() : Monotonic.elapsed();
}

qint64 AppStudyClock::GetOpenGap(qint64 Now) const
{
    if (!bForeground || Activities.empty())
    {
        return 0;
    }

    int IdleLimitSeconds = 0;

    for (const FActivity& Activity : Activities)
    {
        IdleLimitSeconds = std::max(IdleLimitSeconds, Activity.IdleLimitSeconds);
    }

    return std::clamp<qint64>(Now - LastMark, 0, static_cast<qint64>(IdleLimitSeconds) * 1000);
}

bool AppStudyClock::IsOnScreen(const QObject* Session) const
{
    return Session != nullptr
        && std::any_of(Activities.begin(), Activities.end(),
                       [Session](const FActivity& Activity) { return Activity.Session == Session; });
}

void AppStudyClock::Credit()
{
    const qint64 Now = GetNow();
    const qint64 Studied = GetOpenGap(Now);

    LastMark = Now;

    if (Studied <= 0)
    {
        return;
    }

    std::vector<const QObject*> Credited;

    for (const FActivity& Activity : Activities)
    {
        if (Activity.Session == nullptr
            || std::find(Credited.begin(), Credited.end(), Activity.Session) != Credited.end())
        {
            continue;
        }

        StudiedBySession[Activity.Session] += Studied;
        Credited.push_back(Activity.Session);
    }

    const FTDayNumber Today = GetTodayDayNumber();

    if (UnrecordedMilliseconds > 0 && Today != UnrecordedDay)
    {
        Record();
    }

    UnrecordedDay = Today;
    UnrecordedMilliseconds += Studied;

    if (UnrecordedMilliseconds >= RecordIntervalMilliseconds)
    {
        Record();
    }
}

AppStudyStopwatch::AppStudyStopwatch(const QObject* InSession)
    : Session(InSession)
{
}

void AppStudyStopwatch::Start()
{
    Base = AppStudyClock::Get().GetStudyMilliseconds(Session);
    bValid = true;
}

void AppStudyStopwatch::Invalidate()
{
    bValid = false;
}

bool AppStudyStopwatch::IsValid() const
{
    return bValid;
}

qint64 AppStudyStopwatch::GetElapsed() const
{
    return bValid ? AppStudyClock::Get().GetStudyMilliseconds(Session) - Base : 0;
}
