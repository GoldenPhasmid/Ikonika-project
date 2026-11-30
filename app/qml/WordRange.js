.pragma library

function isWordCharacter(character)
{
    return character.toLowerCase() !== character.toUpperCase() || /[0-9'’\-]/.test(character)
}

function wordRange(text, index)
{
    if (index < 0 || index >= text.length || !isWordCharacter(text.charAt(index)))
    {
        return null
    }

    let start = index
    let end = index + 1

    while (start > 0 && isWordCharacter(text.charAt(start - 1)))
    {
        --start
    }

    while (end < text.length && isWordCharacter(text.charAt(end)))
    {
        ++end
    }

    return { start: start, end: end }
}
