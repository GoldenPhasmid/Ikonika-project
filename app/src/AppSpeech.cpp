#include "AppSpeech.h"

#include "core/FTLog.h"
#include "core/FTSettings.h"

#include <QMetaObject>
#include <QSettings>

#include <algorithm>

AppSpeech* AppSpeech::CurrentInstance = nullptr;

AppSpeech::AppSpeech()
{
    connect(this, &AppSpeech::speechReleased, this, &AppSpeech::SpeakPending);
}

AppSpeech& AppSpeech::Get()
{
    static AppSpeech NoOpInstance;

    return CurrentInstance != nullptr ? *CurrentInstance : NoOpInstance;
}

void AppSpeech::SetInstance(AppSpeech* NewInstance)
{
    CurrentInstance = NewInstance;
}

bool AppSpeech::IsSentence(const QString& Text)
{
    return Text.split(QChar::Space, Qt::SkipEmptyParts).size() >= MinimumSentenceWords;
}

void AppSpeech::Speak(const QString& Text, const QString& LanguageCode)
{
    SpeakAtRate(Text, LanguageCode, IsSentence(Text) ? GetSentenceSpeed() : 1.0f);
}

static QString PlatformVoiceKey(const QString& LanguageCode)
{
    return QStringLiteral("audio/platformVoice/") + LanguageCode;
}

QString AppSpeech::GetPlatformVoiceId(const QString& LanguageCode) const
{
    return FTSettings::Get().OpenStore().value(PlatformVoiceKey(LanguageCode)).toString();
}

void AppSpeech::SetPlatformVoiceId(const QString& LanguageCode, const QString& Id)
{
    QSettings Settings{FTSettings::Get().OpenStore()};
    const QString Key{PlatformVoiceKey(LanguageCode)};

    if (Id.isEmpty())
    {
        Settings.remove(Key);
    }
    else
    {
        Settings.setValue(Key, Id);
    }

    emit platformVoiceChanged(LanguageCode);
}

float AppSpeech::GetSentenceSpeed() const
{
    const QSettings Settings(FTSettings::Get().OpenStore());

    return std::clamp(Settings.value(SentenceSpeedKey, DefaultSentenceSpeed).toFloat(), MinimumSpeechSpeed, MaximumSpeechSpeed);
}

void AppSpeech::SetSentenceSpeed(float Value)
{
    FTSettings::Get().Write(SentenceSpeedKey, std::clamp(Value, MinimumSpeechSpeed, MaximumSpeechSpeed));

    emit sentenceSpeedChanged();
}

float AppSpeech::GetSentencePause() const
{
    const QSettings Settings(FTSettings::Get().OpenStore());

    return std::clamp(Settings.value(SentencePauseKey, DefaultSentencePause).toFloat(), 0.0f, MaximumSentencePause);
}

void AppSpeech::SetSentencePause(float Value)
{
    FTSettings::Get().Write(SentencePauseKey, std::clamp(Value, 0.0f, MaximumSentencePause));

    emit sentencePauseChanged();
}

float AppSpeech::GetNarrationPause() const
{
    return GetSentencePause() / GetSentenceSpeed();
}

void AppSpeech::SpeakAtRate(const QString& Text, const QString& LanguageCode, float RateScale)
{
    FollowUpRequest.reset();

    Enqueue(FSpeechRequest{Text, LanguageCode, RateScale});
    UpdateBusy();
}

void AppSpeech::SpeakAfterCurrent(const QString& Text, const QString& LanguageCode)
{
    if (Text.isEmpty() || LanguageCode.isEmpty())
    {
        return;
    }

    if (!PendingRequest.has_value() && !bSpeechInFlight)
    {
        qCInfo(LogSpeech) << "no speech to follow, dropped:" << Text;

        return;
    }

    FollowUpRequest = FSpeechRequest{Text, LanguageCode, IsSentence(Text) ? GetSentenceSpeed() : 1.0f};

    UpdateBusy();
}

void AppSpeech::Enqueue(const FSpeechRequest& Request)
{
#if defined(IKONIKA_DESKTOP)
    if (FTAudioPlayer::IsPlaybackSuspended())
    {
        return;
    }
#endif

    if (Request.Text.isEmpty() || Request.LanguageCode.isEmpty())
    {
        return;
    }

    const bool bDispatchQueued = PendingRequest.has_value();

    PendingRequest = Request;

    if (!bDispatchQueued)
    {
        QMetaObject::invokeMethod(this, &AppSpeech::SpeakPending, Qt::QueuedConnection);
    }
}

void AppSpeech::SpeakFollowUp()
{
    if (!FollowUpRequest.has_value())
    {
        return;
    }

    const FSpeechRequest Request = *FollowUpRequest;
    FollowUpRequest.reset();

    qCInfo(LogSpeech) << "speaking the follow-up:" << Request.Text;

    Enqueue(Request);
}

void AppSpeech::SpeakPending()
{
#if defined(IKONIKA_DESKTOP)
    if (FTAudioPlayer::IsPlaybackSuspended())
    {
        PendingRequest.reset();
        UpdateBusy();

        return;
    }
#endif

    if (!PendingRequest.has_value())
    {
        return;
    }

    if (IsSpeechHeld())
    {
        qCInfo(LogSpeech) << "speech held until the screen transition ends:" << PendingRequest->Text;

        return;
    }

    const FSpeechRequest Request = *PendingRequest;
    PendingRequest.reset();
    bSpeechInFlight = true;

    qCDebug(LogSpeech) << "speak request:" << Request.Text << "language:" << Request.LanguageCode;

    SpeakNow(Request);
}

void AppSpeech::ReportSpeaking(bool bValue)
{
    const bool bChanged = bSpeaking.fetchAndStoreRelaxed(bValue ? 1 : 0) != (bValue ? 1 : 0);

    if (bValue && !bChanged)
    {
        return;
    }

    QMetaObject::invokeMethod(this, [this, bValue, bChanged]()
    {
        if (bChanged)
        {
            emit speakingChanged(bValue);
        }

        if (!bValue)
        {
            FinishSpeech();
        }
    }, Qt::QueuedConnection);
}

void AppSpeech::FinishSpeech()
{
    bSpeechInFlight = false;

    SpeakFollowUp();
    UpdateBusy();
}

void AppSpeech::UpdateBusy()
{
    const bool bNowBusy = PendingRequest.has_value() || FollowUpRequest.has_value() || bSpeechInFlight;

    if (bNowBusy == bBusy)
    {
        return;
    }

    bBusy = bNowBusy;

    qCDebug(LogSpeech) << "speech busy:" << bBusy;

    emit busyChanged(bBusy);
}

void AppSpeech::ReportNarrationStarted(int Id)
{
    QMetaObject::invokeMethod(this, [this, Id]() { emit narrationStarted(Id); }, Qt::QueuedConnection);
}

void AppSpeech::ReportNarrationFinished(int Id)
{
    QMetaObject::invokeMethod(this, [this, Id]() { emit narrationFinished(Id); }, Qt::QueuedConnection);
}

void AppSpeech::ReportNarrationFailed()
{
    QMetaObject::invokeMethod(this, [this]() { emit narrationFailed(); }, Qt::QueuedConnection);
}

void AppSpeech::ReportNarrationPlayRequested()
{
    QMetaObject::invokeMethod(this, [this]() { emit narrationPlayRequested(); }, Qt::QueuedConnection);
}

void AppSpeech::ReportNarrationPauseRequested()
{
    QMetaObject::invokeMethod(this, [this]() { emit narrationPauseRequested(); }, Qt::QueuedConnection);
}

void AppSpeech::ReportNarrationStopRequested()
{
    QMetaObject::invokeMethod(this, [this]() { emit narrationStopRequested(); }, Qt::QueuedConnection);
}

void AppSpeech::holdSpeech()
{
    ++HoldCount;
}

void AppSpeech::releaseSpeech()
{
    if (HoldCount == 0)
    {
        qCWarning(LogSpeech) << "Speech released with no hold on it";

        return;
    }

    if (--HoldCount == 0)
    {
        emit speechReleased();
    }
}

void AppSpeech::stopSpeech()
{
    PendingRequest.reset();
    FollowUpRequest.reset();
    bSpeechInFlight = false;

    qCInfo(LogSpeech) << "Learner stopped the speech";

    StopSpeaking();
    UpdateBusy();
}

bool AppSpeech::IsSpeechHeld() const
{
    return HoldCount > 0;
}

void AppSpeech::SilenceSpeech()
{
    ++SilenceCount;
}

void AppSpeech::UnsilenceSpeech()
{
    if (SilenceCount == 0)
    {
        qCWarning(LogSpeech) << "Speech unsilenced with no silence on it";

        return;
    }

    --SilenceCount;
}

bool AppSpeech::IsSpeechSilenced() const
{
    return SilenceCount > 0;
}

bool AppSpeech::AllowsAutomaticSpeech() const
{
    if (FTSettings::Get().GetSpeechRules().bAutoSpeak)
    {
        return true;
    }

    qCInfo(LogSpeech) << "automatic speech skipped, turned off in settings";

    return false;
}

void AppSpeech::SetAutoSpeak(bool bValue)
{
    FTSettings::Get().SetAutoSpeak(bValue);

    emit autoSpeakChanged(bValue);
}
