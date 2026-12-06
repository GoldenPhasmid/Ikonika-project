.pragma library

// The catalog entry of a language whose dictionary is not installed, or null when it is installed
// or the catalog does not list it.
function entryFor(languages, code)
{
    if (!code || code.length === 0)
    {
        return null
    }

    const entry = languages.find(candidate => candidate.code === code)

    return entry !== undefined && !entry.installed ? entry : null
}
