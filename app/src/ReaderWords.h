#pragma once

#include <QString>

#include <utility>

inline bool IsReaderWordCharacter(QChar Character)
{
    return Character.isLetter() || Character.isDigit()
        || Character == QLatin1Char('\'') || Character == QChar(0x2019)
        || Character == QLatin1Char('-');
}

inline std::pair<int, int> GrowToReaderWords(const QString& Text, int First, int End)
{
    if (First < 0 || End > Text.length() || First >= End)
    {
        return {First, End};
    }

    while (First > 0 && IsReaderWordCharacter(Text.at(First)) && IsReaderWordCharacter(Text.at(First - 1)))
    {
        --First;
    }

    while (End < Text.length() && IsReaderWordCharacter(Text.at(End - 1)) && IsReaderWordCharacter(Text.at(End)))
    {
        ++End;
    }

    return {First, End};
}
