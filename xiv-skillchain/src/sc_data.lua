-- Aggregation only: all leaves are loaded in separate entry slices.
local out={weapon={},mob={},blue={},trusts={}}
for _,r in ipairs(require('src.budget_data.sc_000')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_001')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_002')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_003')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_004')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_005')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_006')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_007')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_008')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_009')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_010')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_011')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_012')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_013')) do out[r[1]][r[2]]=r[3] end
for _,r in ipairs(require('src.budget_data.sc_014')) do out[r[1]][r[2]]=r[3] end
return out
