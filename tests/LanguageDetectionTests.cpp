#include <catch2/catch_test_macros.hpp>

#include "core/FTLanguageDetection.h"

#include <string>
#include <vector>

TEST_CASE("Language detection names the language of a book's text", "[reader]")
{
    const std::vector<std::string> French{
        "Chapitre premier",
        "Le soleil se levait à peine lorsque Marie quitta la maison de son père.",
        "Elle marchait lentement le long de la rivière, en pensant à la lettre qu'elle avait reçue la veille.",
        "« Je ne sais pas si je dois revenir », dit-elle à voix basse."};

    const std::vector<std::string> Spanish{
        "Capítulo primero",
        "El sol apenas salía cuando María dejó la casa de su padre.",
        "Caminaba despacio a lo largo del río, pensando en la carta que había recibido la noche anterior.",
        "«No sé si debo volver», dijo en voz baja."};

    const std::vector<std::string> English{
        "Chapter one",
        "The sun was barely rising when Mary left her father's house.",
        "She walked slowly along the river, thinking about the letter she had received the night before.",
        "\"I do not know whether I should come back,\" she said quietly."};

    CHECK(DetectTextLanguage(French) == "fr");
    CHECK(DetectTextLanguage(Spanish) == "es");
    CHECK(DetectTextLanguage(English) == "en");
}

TEST_CASE("Language detection reports an undetermined language for text without words", "[reader]")
{
    CHECK(DetectTextLanguage({}) == UndeterminedLanguage);
    CHECK(DetectTextLanguage({"12345 67890", "* * *"}) == UndeterminedLanguage);
}

TEST_CASE("A book's metadata language tag reduces to the two-letter code the voice speaks", "[reader]")
{
    CHECK(NormalizeLanguageTag("en-UK") == "en");
    CHECK(NormalizeLanguageTag("EN") == "en");
    CHECK(NormalizeLanguageTag("fr_FR") == "fr");
    CHECK(NormalizeLanguageTag("rus") == "ru");
    CHECK(NormalizeLanguageTag("fr") == "fr");
    CHECK(NormalizeLanguageTag("") == UndeterminedLanguage);
    CHECK(NormalizeLanguageTag("und") == UndeterminedLanguage);
    CHECK(NormalizeLanguageTag("xx-nonsense") == UndeterminedLanguage);
}

TEST_CASE("Language detection weighs the whole book rather than the passage at its middle", "[reader]")
{
    const std::vector<std::string> Stories{
        "Un día un pollo entra en un bosque y una bellota cae sobre su cabeza.",
        "El pobre pollo cree que el cielo ha caído sobre él y corre para informar al rey.",
        "En el camino encuentra una gallina que le pregunta adónde va con tanta prisa.",
        "La madre del Poniente dio a la niña una taza de oro para vender en casa del platero.",
        "Cuando los perros entran en las iglesias, las puertas suelen estar abiertas de par en par.",
        "El molinero vivía con su hija en una casa pequeña al lado del río, lejos del pueblo.",
        "Todos los domingos el viejo soldado contaba a los niños historias de guerras antiguas.",
        "La reina mandó llamar a sus consejeros porque no sabía qué hacer con el príncipe perezoso."};

    const std::vector<std::string> Glossary{
        "encantamiento m. enchantment", "encender to light", "encerrar to lock up", "encierro m. imprisonment",
        "encontrar to meet, find", "enemigo m. enemy", "enfermedad f. illness", "enfermo ill, sick; m. patient",
        "enojado angry, vexed, in bad humor", "ensayar to rehearse, practise", "entender to understand",
        "entonces then; por entonces at that time", "entrada f. entrance", "entregar to deliver, hand over",
        "envejecer to grow old", "enviar to send", "envidioso envious", "modesto modest", "molinero m. miller",
        "momento m. moment; importance", "moneda f. coin", "montar to mount", "monte m. mountain",
        "mordaza f. gag", "moribundo dying", "mosca f. fly", "motivo m. motive", "movimiento m. movement",
        "mozo m. porter", "muebles m. pl. furniture", "muerte f. death", "mujer f. woman, wife",
        "encontraron 3 pl. pret. ind. encontró 1 sing. pret. ind. encuentra 3 sing. pres. ind. of encontrar",
        "entender to understand; entender de to be a judge of", "entró 3 sing. pret. ind. of entrar",
        "morir, morirse to die", "moverá 1 sing. fut. ind. movía 1 and 3 sing. imp. ind. of mover",
        "ind., indicative", "pret., preterite", "subj., subjunctive", "pl., plural", "sing., singular"};

    std::vector<std::string> Book;

    for (int Copy = 0; Copy < 40; ++Copy)
    {
        Book.insert(Book.end(), Stories.begin(), Stories.end());
    }

    for (int Copy = 0; Copy < 80; ++Copy)
    {
        Book.insert(Book.end(), Glossary.begin(), Glossary.end());
    }

    CHECK(DetectTextLanguage(Book) == "es");
}

