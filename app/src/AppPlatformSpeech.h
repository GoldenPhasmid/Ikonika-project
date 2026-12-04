#pragma once

#include "AppSpeech.h"

#include <QHash>
#include <QThreadPool>

class AppPlatformSpeech : public AppSpeech
{
    Q_OBJECT

public:
    AppPlatformSpeech();

    void ReloadFromSettings() override;

    void Prewarm() override;

    void SetSpeed(float Value) override;
    void SetEnabled(bool bValue) override;

    bool IsAvailable() const override;
    bool IsEnabled() const override;
    float GetSpeed() const override;
    QList<FTPlatformVoice> GetPlatformVoices(const QString& LanguageCode) const override;
    bool OpenVoiceSettings() override;

    bool CanNarrate() const override;
    void QueueNarration(int Id, const QString& Text, const QString& LanguageCode) override;
    void StopNarration() override;
    bool PauseNarration() override;
    bool ResumeNarration() override;
    void UpdateNarrationSession(const QString& Title, bool bStarted, bool bPlaying) override;

protected:
    void SpeakNow(const FSpeechRequest& Request) override;
    void StopSpeaking() override;

private:
    void ApplyStoredSettings();

    QThreadPool NarrationPool;
    mutable QHash<QString, QList<FTPlatformVoice>> VoiceCache;

    float Speed = 1.0f;
    bool bEnabled = true;
};
