#include "AppStudyActivity.h"

#include "AppStudyClock.h"

AppStudyActivity::AppStudyActivity(QObject* Parent)
    : QObject(Parent)
    , IdleLimitSeconds(AppStudyClock::DefaultIdleLimitSeconds)
{
}

AppStudyActivity::~AppStudyActivity()
{
    AppStudyClock::Get().ClearActivity(this);
}

bool AppStudyActivity::IsActive() const
{
    return bActive;
}

void AppStudyActivity::SetActive(bool bValue)
{
    if (bActive == bValue)
    {
        return;
    }

    bActive = bValue;
    Apply();
    emit activeChanged();
}

QObject* AppStudyActivity::GetSession() const
{
    return Session;
}

void AppStudyActivity::SetSession(QObject* Value)
{
    if (Session == Value)
    {
        return;
    }

    Session = Value;
    Apply();
    emit sessionChanged();
}

int AppStudyActivity::GetIdleLimit() const
{
    return IdleLimitSeconds;
}

void AppStudyActivity::SetIdleLimit(int Value)
{
    if (IdleLimitSeconds == Value)
    {
        return;
    }

    IdleLimitSeconds = Value;
    Apply();
    emit idleLimitChanged();
}

void AppStudyActivity::Apply()
{
    if (!bActive)
    {
        AppStudyClock::Get().ClearActivity(this);

        return;
    }

    AppStudyClock::Get().SetActivity(this, Session.data(), IdleLimitSeconds);
}
