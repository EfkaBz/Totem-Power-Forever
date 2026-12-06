-- Totem Power (Forever): localization (chosen in the window; "auto" = client language)
-- English strings are the keys; totem names come from the game itself (already translated)
local _, ns = ...

-- game locale, button text, native name (menu order)
ns.LANGS = {
  { "enUS", "EN", "English" },
  { "frFR", "FR", "Français" },
}

ns.LOCALES = {}
for _, l in ipairs(ns.LANGS) do ns.LOCALES[l[1]] = {} end

-- client locales without their own strings use the closest language
local CLIENT = { enGB = "enUS", frCA = "frFR" }

function ns.ClientLang()
  local locale = GetLocale()
  locale = CLIENT[locale] or locale
  return ns.LOCALES[locale] and locale or "enUS"
end

-- active language, set at ADDON_LOADED from the saved choice (ns.ApplyLanguage)
ns.LANG = ns.ClientLang()

function ns.ApplyLanguage(lang)
  ns.LANG = ns.LOCALES[lang] and lang or ns.ClientLang()
end

-- a missing translation falls back to the key
ns.L = setmetatable({}, { __index = function(_, k) return ns.LOCALES[ns.LANG][k] or k end })

-- game font of a language (both use the Latin alphabet)
function ns.FontPath(lang)
  if lang == ns.ClientLang() then return STANDARD_TEXT_FONT end
  return "Fonts\\FRIZQT__.TTF"
end
