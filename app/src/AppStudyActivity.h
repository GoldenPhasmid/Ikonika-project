#pragma once

#include <QObject>
#include <QPointer>
#include <QtQml/qqmlregistration.h>

class AppStudyActivity : public QObject
{
    Q_OBJECT
    QML_NAMED_ELEMENT(StudyActivity)

    Q_PROPERTY(bool active READ IsActive WRITE SetActive NOTIFY activeChanged)
    Q_PROPERTY(QObject* session READ GetSession WRITE SetSession NOTIFY sessionChanged)
    Q_PROPERTY(int idleLimit READ GetIdleLimit WRITE SetIdleLimit NOTIFY idleLimitChanged)

public:
    explicit AppStudyActivity(QObject* Parent = nullptr);
    ~AppStudyActivity() override;

    bool IsActive() const;
    void SetActive(bool bValue);

    QObject* GetSession() const;
    void SetSession(QObject* Value);

    int GetIdleLimit() const;
    void SetIdleLimit(int Value);

signals:
    void activeChanged();
    void sessionChanged();
    void idleLimitChanged();

private:
    void Apply();

    bool bActive = false;
    QPointer<QObject> Session;
    int IdleLimitSeconds;
};
