ModifierImmuneToSpellsByEnemy = require './modifierImmuneToSpellsByEnemy'

class ModifierVeil extends ModifierImmuneToSpellsByEnemy

  type: "ModifierVeil"
  @type: "ModifierVeil"

  @isKeyworded: true
  @keywordDefinition: "Cannot be targeted by enemy spells."
  @modifierName: "Veil"
  @description: "Cannot be targeted by enemy spells."

  fxResource: ["FX.Modifiers.ModifierImmuneToSpells"]

module.exports = ModifierVeil
