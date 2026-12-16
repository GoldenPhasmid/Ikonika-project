#pragma once

#include "core/FTCardStore.h"
#include "core/FTDictionaryRepository.h"

#include <QObject>
#include <QString>
#include <QStringList>
#include <QUrl>
#include <QVariantList>
#include <qqmlintegration.h>

#include <string>
#include <unordered_map>
#include <vector>

class VocabularyController : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("The screens are given their controllers")

    Q_PROPERTY(int notLearnedCount READ GetNotLearnedCount NOTIFY vocabularyChanged)
    Q_PROPERTY(int learningCount READ GetLearningCount NOTIFY vocabularyChanged)
    Q_PROPERTY(int learnedCount READ GetLearnedCount NOTIFY vocabularyChanged)
    Q_PROPERTY(QVariantList learningQuarterCounts READ GetLearningQuarterCounts NOTIFY vocabularyChanged)

    Q_PROPERTY(QString search READ GetSearch WRITE SetSearch NOTIFY viewChanged)
    Q_PROPERTY(QStringList filterKeys READ GetFilterKeys WRITE SetFilterKeys NOTIFY viewChanged)
    Q_PROPERTY(QString sortKey READ GetSortKey WRITE SetSortKey NOTIFY viewChanged)
    Q_PROPERTY(bool sortDescending READ IsSortDescending WRITE SetSortDescending NOTIFY viewChanged)

    Q_PROPERTY(QVariantList visibleCards READ GetVisibleCards NOTIFY viewChanged)
    Q_PROPERTY(int filteredCount READ GetFilteredCount NOTIFY viewChanged)

    Q_PROPERTY(qint64 deckId READ GetDeckId WRITE SetDeckId NOTIFY vocabularyChanged)
    Q_PROPERTY(QString userDeckId READ GetUserDeckId WRITE SetUserDeckId NOTIFY vocabularyChanged)
    Q_PROPERTY(QString deckName READ GetDeckName NOTIFY vocabularyChanged)
    Q_PROPERTY(int deckNewCount READ GetDeckNewCount NOTIFY vocabularyChanged)

public:
    explicit VocabularyController(QObject* Parent = nullptr);

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void resetView();

    Q_INVOKABLE void speakWord(const QString& Word) const;

    Q_INVOKABLE bool removeCard(const QString& CardId);

    Q_INVOKABLE bool resetCardProgress(const QString& CardId);

    Q_INVOKABLE bool completeCardProgress(const QString& CardId);

    Q_INVOKABLE bool markWordKnown(const QString& Word, const QString& PartOfSpeech, int Gender,
                                   const QString& MeaningGist);

    /** Language is the card's foreign language. Empty for the language being learned. */
    Q_INVOKABLE bool addCard(const QString& Word, const QString& Translation,
                             const QString& PartOfSpeech = QString(), int Gender = -1,
                             bool bReadingChosen = false, const QString& MeaningGist = QString(), const QString& Hint = QString(),
                             const QString& Language = QString());

    Q_INVOKABLE bool updateCard(const QString& CardId, const QString& Word,
                                const QString& Translation, int Gender,
                                const QString& PartOfSpeech, const QString& MeaningGist, const QString& Hint = QString());

    Q_INVOKABLE int findWordTranslationStage(const QString& Word, const QString& Translation) const;

    Q_INVOKABLE bool importFromFile(const QString& Path);

    Q_INVOKABLE bool exportToFile(const QUrl& File) const;

    Q_INVOKABLE int practiceCount(const QStringList& Keys) const;

    static bool MatchesFilter(const FTCard& Card, const QString& Key);
    static bool MatchesAnyFilter(const FTCard& Card, const QStringList& Keys);

    int GetNotLearnedCount() const;
    int GetLearningCount() const;
    int GetLearnedCount() const;
    QVariantList GetLearningQuarterCounts() const;

    QString GetSearch() const;
    void SetSearch(const QString& Value);

    QStringList GetFilterKeys() const;
    void SetFilterKeys(const QStringList& Value);

    QString GetSortKey() const;
    void SetSortKey(const QString& Value);

    bool IsSortDescending() const;
    void SetSortDescending(bool Value);

    QVariantList GetVisibleCards() const;
    int GetFilteredCount() const;

    qint64 GetDeckId() const;
    void SetDeckId(qint64 Value);
    QString GetUserDeckId() const;
    void SetUserDeckId(const QString& Value);
    QString GetDeckName() const;
    int GetDeckNewCount() const;

signals:
    void vocabularyChanged();
    void cardAdded(const QString& CardId);
    void viewChanged();

private:
    void HandleLanguagesChanged();
    void Load();
    void ShowCards();
    void LoadDeck();
    void LoadUserDeck();
    void LoadWordGrades();
    const FTWordGrade* FindWordGrade(const FTCard& Card) const;
    void ClearView();
    void RebuildView();

    int CountMatching(const QString& Key) const;

    bool MatchesFilters(const FTCard& Card) const;
    bool MatchesSearch(const FTCard& Card, bool bIncludeTranslation) const;

    std::vector<FTCardHandle> VocabularyCards;
    std::vector<FTCardHandle> Cards;
    std::unordered_map<std::string, FTWordGrade> WordGrades;

    qint64 DeckId = 0;
    QString UserDeckId;
    QString DeckName;
    int DeckNewCount = 0;

    QString Search;
    QStringList FilterKeys;
    QString SortKey = QStringLiteral("lastupdated");
    bool bSortDescending = false;
    bool bSortChosen = false;

    QVariantList VisibleCards;
};
