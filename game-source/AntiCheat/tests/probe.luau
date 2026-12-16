-- Probe: o Lune consegue requerer os modulos .lua do staging?
local ACConfig = require("../src/ACConfig")
print("require ok", type(ACConfig), ACConfig.version)
