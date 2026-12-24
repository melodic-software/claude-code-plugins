def san: tostring | gsub("[[:cntrl:]]"; "?");
def mk($i): .extraKnownMarketplaces as $m | ($m | keys[$i]) as $k | {key: $k, value: $m[$k]};
def ep: .enabledPlugins | if type == "object" then . else {} end;
