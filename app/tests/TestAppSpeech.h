#pragma once

#include "AppSpeech.h"

#include <vector>

namespace
{
    class FMockAppSpeech : public AppSpeech
    {
    public:
        void SpeakAtRate(const QString& Text, const QString& LanguageCode, float RateScale) override
        {
            ++SpeakCount;
            LastText = Text;
            LastLanguage = LanguageCode;
            LastRateScale = RateScale;
            FollowUpText.clear();
            SpokenTexts.push_back(Text);
        }

        void SpeakAfterCurrent(const QString& Text, const QString& LanguageCode) override
        {
            Q_UNUSED(LanguageCode);

            FollowUpText = Text;
            FollowUpTexts.push_back(Text);
        }

        void SetEnabled(bool bValue) override
        {
            bEnabled = bValue;

            emit enabledChanged(bValue);
        }

        bool IsEnabled() const override
        {
            return bEnabled;
        }

        int GetVoiceCount() const override
        {
            return static_cast<int>(Voices.size());
        }

        FTVoiceInfo GetVoiceInfo(int Index) const override
        {
            return Index >= 0 && Index < GetVoiceCount() ? Voices[static_cast<size_t>(Index)] : FTVoiceInfo{};
        }

        int GetActiveVoice() const override
        {
            return ActiveVoice;
        }

        float GetSentenceSpeed() const override
        {
            return SentenceSpeed;
        }

        std::vector<FTVoiceInfo> Voices;
        int ActiveVoice = 0;
        bool bEnabled = true;
        int SpeakCount = 0;
        QString LastText;
        QString LastLanguage;
        QString FollowUpText;
        std::vector<QString> SpokenTexts;
        std::vector<QString> FollowUpTexts;
        float LastRateScale = 0.0f;
        float SentenceSpeed = 1.0f;
    };

    class FDispatchRecordingSpeech : public AppSpeech
    {
    public:
        std::vector<QString> DispatchedTexts;

    protected:
        void SpeakNow(const FSpeechRequest& Request) override
        {
            DispatchedTexts.push_back(Request.Text);
        }
    };

    struct FAppSpeechGuard
    {
        FMockAppSpeech Mock;

        FAppSpeechGuard()
        {
            AppSpeech::SetInstance(&Mock);
        }

        ~FAppSpeechGuard()
        {
            AppSpeech::SetInstance(nullptr);
        }
    };
}
