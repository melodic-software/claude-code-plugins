any(.jobs[]?; .name == "CI Status" and any(.steps[]?; .name == "Note a draft" and .conclusion == "success"))
