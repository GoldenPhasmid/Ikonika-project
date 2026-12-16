#pragma once

#include "core/FTSpeech.h"

#include <QAtomicInteger>
#include <QJSEngine>
#include <QList>
#include <QMutex>
#include <QObject>
#include <QQmlEngine>
#include <QString>
#include <QtQml/qqmlregistration.h>

#include <optional>

struct FSpeechRequest
{
    QString Text;
    QString LanguageCode;
    float RateScale = 1.0f;
};

struct FTPlatformVoice
{
    QString Id;
    QString Name;
};

class AppSpeech : public QObject
{
    Q_OBJECT

    Q_PROPERTY(bool speaking READ IsSpeaking NOTIFY speakingChanged)
    Q_PROPERTY(bool busy READ IsBusy NOTIFY busyChanged)

public:
    static AppSpeech& Get();
    static void SetInstance(AppSpeech* NewInstance);

    static constexpr float SlowRateScale = 0.6f;
    static constexpr int MinimumSentenceWords = 4;
    static constexpr float DefaultSentenceSpeed = 0.85f;
    static constexpr float DefaultSentencePause = 0.25f;
    static constexpr float MaximumSentencePause = 1.0f;

    ~AppSpeech() override = default;

    virtual void Prewarm() {}
    virtual void Reload() {}
    virtual void ReloadFromSettings() {}
    virtual void Unload() {}

    /** Text of MinimumSentenceWords or more words is a sentence and plays at the sentence speed,
        anything shorter at the plain speech rate. */
    void Speak(const QString& Text, const QString& LanguageCode);

    static bool IsSentence(const QString& Text);

    virtual void SpeakAtRate(const QString& Text, const QString& LanguageCode, float RateScale);

    virtual void SpeakAfterCurrent(const QString& Text, const QString& LanguageCode);

    virtual void SetActiveVoice(int Index) { Q_UNUSED(Index); }
    virtual void SetSpeed(float Value) { Q_UNUSED(Value); }
    virtual void SetSpeakerId(int Value) { Q_UNUSED(Value); }
    virtual void SetEnabled(bool bValue) { Q_UNUSED(bValue); }
    virtual void SetCachedLineCount(int Value) { Q_UNUSED(Value); }
    virtual void SetPreferredVoiceName(const QString& LanguageCode, const QString& Name) { Q_UNUSED(LanguageCode); Q_UNUSED(Name); }

    virtual bool IsAvailable() const { return false; }
    virtual bool IsEnabled() const { return true; }
    virtual int GetVoiceCount() const { return 0; }
    virtual FTVoiceInfo GetVoiceInfo(int Index) const { Q_UNUSED(Index); return {}; }
    virtual int GetActiveVoice() const { return 0; }
    virtual int GetSpeakerId() const { return 0; }
    virtual QString GetPreferredVoiceName(const QString& LanguageCode) const { Q_UNUSED(LanguageCode); return {}; }
    virtual QList<FTPlatformVoice> GetPlatformVoices(const QString& LanguageCode) const { Q_UNUSED(LanguageCode); return {}; }
    virtual bool OpenVoiceSettings() { return false; }
    virtual float GetSpeed() const { return 1.0f; }

    QString GetPlatformVoiceId(const QString& LanguageCode) const;
    void SetPlatformVoiceId(const QString& LanguageCode, const QString& Id);

    /** Multiplier on the speech rate for whole sentences: sentence training and read aloud. Stored
        beside the speech rate, so it follows the open workspace. */
    virtual float GetSentenceSpeed() const;
    virtual void SetSentenceSpeed(float Value);

    /** Silence between two read-aloud sentences, in seconds, at the plain sentence speed. */
    float GetSentencePause() const;
    void SetSentencePause(float Value);

    /** The sentence pause as read aloud plays it: longer at a slower sentence speed, shorter at a faster one. */
    float GetNarrationPause() const;

    virtual QMutex& Lock() { return DefaultLock; }

    virtual bool CanNarrate() const { return false; }
    virtual void QueueNarration(int Id, const QString& Text, const QString& LanguageCode)
    {
        Q_UNUSED(Id);
        Q_UNUSED(Text);
        Q_UNUSED(LanguageCode);
    }
    virtual void StopNarration() {}
    virtual bool PauseNarration() { return false; }
    virtual bool ResumeNarration() { return false; }
    virtual void UpdateNarrationSession(const QString& Title, bool bStarted, bool bPlaying)
    {
        Q_UNUSED(Title);
        Q_UNUSED(bStarted);
        Q_UNUSED(bPlaying);
    }

    void ReportNarrationStarted(int Id);
    void ReportNarrationFinished(int Id);
    void ReportNarrationFailed();
    void ReportNarrationPlayRequested();
    void ReportNarrationPauseRequested();
    void ReportNarrationStopRequested();

    bool IsSpeaking() const { return bSpeaking.loadRelaxed() != 0; }
    bool IsBusy() const { return bBusy; }

    /** Safe from any thread: the change reaches listeners on this object's thread. */
    void ReportSpeaking(bool bValue);

    Q_INVOKABLE void holdSpeech();
    Q_INVOKABLE void releaseSpeech();

    /** Cuts off the word or sentence the last Speak started. Read aloud is not touched. */
    Q_INVOKABLE void stopSpeech();

    bool IsSpeechHeld() const;

    void SilenceSpeech();
    void UnsilenceSpeech();
    bool IsSpeechSilenced() const;

    bool AllowsAutomaticSpeech() const;
    void SetAutoSpeak(bool bValue);

signals:
    void ready();
    void speakingChanged(bool bSpeaking);
    void busyChanged(bool bValue);
    void enabledChanged(bool bEnabled);
    void autoSpeakChanged(bool bAutoSpeak);
    void speechReleased();
    void narrationStarted(int Id);
    void narrationFinished(int Id);
    void narrationFailed();
    void narrationPlayRequested();
    void narrationPauseRequested();
    void narrationStopRequested();
    void sentenceSpeedChanged();
    void sentencePauseChanged();
    void platformVoiceChanged(const QString& LanguageCode);

protected:
    AppSpeech();

#if defined(IKONIKA_DESKTOP)
#define IKONIKA_AUDIO_GROUP "audio/desktop/"
#else
#define IKONIKA_AUDIO_GROUP "audio/mobile/"
#endif

    static constexpr const char* SpeedKey = IKONIKA_AUDIO_GROUP "speed";
    static constexpr const char* EnabledKey = "audio/enabled";
    static constexpr const char* SentenceSpeedKey = IKONIKA_AUDIO_GROUP "sentenceSpeed";
    static constexpr const char* SentencePauseKey = IKONIKA_AUDIO_GROUP "sentencePause";

    virtual void SpeakNow(const FSpeechRequest& Request)
    {
        Q_UNUSED(Request);

        ReportSpeaking(false);
    }

    virtual void StopSpeaking() {}

private:
    void Enqueue(const FSpeechRequest& Request);
    void SpeakPending();
    void SpeakFollowUp();
    void FinishSpeech();
    void UpdateBusy();

    std::optional<FSpeechRequest> PendingRequest;
    std::optional<FSpeechRequest> FollowUpRequest;
    QMutex DefaultLock;
    QAtomicInteger<int> bSpeaking{0};
    bool bSpeechInFlight = false;
    bool bBusy = false;
    int HoldCount = 0;
    int SilenceCount = 0;

    static AppSpeech* CurrentInstance;
};

class FScopedSpeechSilence
{
public:
    FScopedSpeechSilence()
    {
        AppSpeech::Get().SilenceSpeech();
    }

    ~FScopedSpeechSilence()
    {
        AppSpeech::Get().UnsilenceSpeech();
    }

    FScopedSpeechSilence(const FScopedSpeechSilence&) = delete;
    FScopedSpeechSilence& operator=(const FScopedSpeechSilence&) = delete;
};

struct AppSpeechSingleton
{
    Q_GADGET
    QML_FOREIGN(AppSpeech)
    QML_SINGLETON
    QML_NAMED_ELEMENT(AppSpeech)

public:
    static AppSpeech* create(QQmlEngine* Engine, QJSEngine*)
    {
        Q_UNUSED(Engine);

        AppSpeech& Instance = AppSpeech::Get();

        QJSEngine::setObjectOwnership(&Instance, QJSEngine::CppOwnership);

        return &Instance;
    }
};
