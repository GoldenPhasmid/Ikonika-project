#include "ReaderWords.h"

#include <catch2/catch_test_macros.hpp>

TEST_CASE("A selection that cuts words grows to cover them", "[reader]")
{
    const QString Text{QStringLiteral("Le vieux chien dort.")};

    const auto [First, End] = GrowToReaderWords(Text, 5, 11);

    REQUIRE(Text.mid(First, End - First) == QStringLiteral("vieux chien"));
}

TEST_CASE("A selection that starts and ends between words stays as it is", "[reader]")
{
    const QString Text{QStringLiteral("Le vieux chien dort.")};

    const auto [First, End] = GrowToReaderWords(Text, 2, 9);

    REQUIRE(First == 2);
    REQUIRE(End == 9);
}
