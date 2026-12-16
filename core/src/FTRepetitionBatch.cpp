#include "core/FTRepetitionBatch.h"

#include "core/FTAnswerComparison.h"
#include "core/FTSettings.h"
#include "core/FTTextNormalization.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <random>
#include <string>
#include <string_view>
#include <unordered_set>

#include "core/FCardSelectorBase.h"

namespace
{
    constexpr std::array<std::string_view, 4> BalancedPartsOfSpeech{"noun", "verb", "adj", "adv"};

    size_t GetBalancedQueue(const std::string& PartOfSpeech)
    {
        if (PartOfSpeech == "name")
        {
            return 0;
        }

        const auto Found = std::find(BalancedPartsOfSpeech.begin(), BalancedPartsOfSpeech.end(), PartOfSpeech);

        return static_cast<size_t>(Found - BalancedPartsOfSpeech.begin());
    }

    std::string MakeSpellingKey(const FTCard& Card)
    {
        return FoldAccents(ExpandLigatures(Card.TargetWord));
    }

    std::vector<std::string> MakeTranslationKeys(const FTCard& Card)
    {
        std::vector<std::string> Keys;

        if (Card.Translation.empty())
        {
            return Keys;
        }

        for (const std::string& Part : SplitTranslations(Card.Translation))
        {
            std::string Key = FoldAccents(StripLeadingParticle(Part));

            if (!Key.empty())
            {
                Keys.push_back(std::move(Key));
            }
        }

        return Keys;
    }

    struct FTSessionWords
    {
        std::unordered_set<std::string> Spellings;
        std::unordered_set<std::string> Translations;

        bool Clashes(const FTCard& Card) const
        {
            if (Spellings.count(MakeSpellingKey(Card)) > 0)
            {
                return true;
            }

            for (const std::string& Key : MakeTranslationKeys(Card))
            {
                if (Translations.count(Key) > 0)
                {
                    return true;
                }
            }

            return false;
        }

        void Add(const FTCard& Card)
        {
            Spellings.insert(MakeSpellingKey(Card));

            for (std::string& Key : MakeTranslationKeys(Card))
            {
                Translations.insert(std::move(Key));
            }
        }
    };
}

int GetTargetRepetitionBatchSize()
{
    return FTSettings::Get().GetRepetitionRules().ReviewWordCount;
}

int GetMaximumRepetitionBatchSize()
{
    return (GetTargetRepetitionBatchSize() * 3 + 1) / 2;
}

std::vector<int> ComputeRepetitionBatchSizes(int TotalCount)
{
    if (TotalCount <= 0)
    {
        return {};
    }

    const int TargetSize = GetTargetRepetitionBatchSize();
    const int MaximumSize = GetMaximumRepetitionBatchSize();

    if (TotalCount <= MaximumSize)
    {
        return {TotalCount};
    }

    int Batches = std::max(
        1, static_cast<int>(std::lround(TotalCount / static_cast<double>(TargetSize))));

    // Rounding to the nearest batch count can still leave one batch at or above the cap (59
    // cards over 2 batches means one of them takes 30) — bumping by one more batch is always
    // enough to fix that for any reasonable due-card count.
    const int WorstCaseSize = (TotalCount + Batches - 1) / Batches;

    if (WorstCaseSize >= MaximumSize)
    {
        ++Batches;
    }

    const int BaseSize = TotalCount / Batches;
    const int Remainder = TotalCount % Batches;

    // The remainder is spread one-per-batch across the first Remainder batches rather than
    // piled onto the last one, so no batch ends up more than one card larger than any other.
    std::vector<int> Sizes(static_cast<size_t>(Batches), BaseSize);

    for (int Index = 0; Index < Remainder; ++Index)
    {
        ++Sizes[static_cast<size_t>(Index)];
    }

    return Sizes;
}

std::vector<std::vector<FTCardHandle>> SplitIntoRepetitionBatches(std::vector<FTCardHandle> DueCards, uint32_t Seed)
{
    std::mt19937 Generator{Seed};
    
    std::shuffle(DueCards.begin(), DueCards.end(), Generator);
    
    std::stable_sort(DueCards.begin(), DueCards.end(),
     [](const FTCardHandle& A, const FTCardHandle& B)
     {
         return A->Stability.value_or(0.0) < B->Stability.value_or(0.0);
     });

    const std::vector<int> Sizes = ComputeRepetitionBatchSizes(static_cast<int>(DueCards.size()));
    const size_t BatchCount = Sizes.size();

    std::vector<std::vector<FTCardHandle>> Batches(BatchCount);
    
    std::vector<FTSessionWords> WordsInBatch(BatchCount);

    for (const FTCardHandle& Card : DueCards)
    {
        int Chosen = -1;

        for (size_t Index = 0; Index < BatchCount; ++Index)
        {
            if (Batches[Index].size() >= static_cast<size_t>(Sizes[Index])
                || WordsInBatch[Index].Clashes(*Card))
            {
                continue;
            }

            Chosen = static_cast<int>(Index);
            break;
        }
        
        if (Chosen < 0)
        {
            for (size_t Index = 0; Index < BatchCount; ++Index)
            {
                if (Batches[Index].size() < static_cast<size_t>(Sizes[Index]))
                {
                    Chosen = static_cast<int>(Index);
                    break;
                }
            }
        }

        WordsInBatch[static_cast<size_t>(Chosen)].Add(*Card);
        Batches[static_cast<size_t>(Chosen)].push_back(Card);
    }

    return Batches;
}

std::vector<FTCardHandle> PickTrainingCards(const std::vector<FTCardHandle>& Pool, size_t Count)
{
    std::vector<std::vector<FTCardHandle>> Queues(BalancedPartsOfSpeech.size() + 1);

    for (const FTCardHandle& Card : Pool)
    {
        Queues[GetBalancedQueue(Card->PartOfSpeech)].push_back(Card);
    }

    std::vector<size_t> Cursors(Queues.size(), 0);
    FTSessionWords Words;
    std::vector<FTCardHandle> Picked;

    while (Picked.size() < Count)
    {
        bool bTookAny = false;

        for (size_t Queue = 0; Queue < Queues.size() && Picked.size() < Count; ++Queue)
        {
            while (Cursors[Queue] < Queues[Queue].size())
            {
                const FTCardHandle& Card = Queues[Queue][Cursors[Queue]++];

                if (!Words.Clashes(*Card))
                {
                    Words.Add(*Card);
                    Picked.push_back(Card);
                    bTookAny = true;

                    break;
                }
            }
        }

        if (!bTookAny)
        {
            break;
        }
    }

    return Picked;
}
