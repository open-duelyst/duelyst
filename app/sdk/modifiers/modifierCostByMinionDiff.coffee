Modifier = require './modifier'
CardType = require 'app/sdk/cards/cardType'

class ModifierCostByMinionDiff extends Modifier

  type: "ModifierCostByMinionDiff"
  @type: "ModifierCostByMinionDiff"

  @modifierName: "Worldcore Weight"
  @description: "This card costs 1 less for each enemy minion and 1 more for each allied minion."

  activeInDeck: false
  activeInHand: true
  activeInSignatureCards: false
  activeOnBoard: false

  maxStacks: 1

  getPrivateDefaults: (gameSession) ->
    p = super(gameSession)
    p.cachedManaDelta = 0
    return p

  getBuffedAttribute: (attributeValue, buffKey) ->
    if buffKey == "manaCost"
      return Math.max(0, attributeValue + @_private.cachedManaDelta)
    else
      return super(attributeValue, buffKey)

  getBuffsAttributes: () ->
    return true

  getBuffsAttribute: (buffKey) ->
    return buffKey == "manaCost" or super(buffKey)

  updateCachedStateAfterActive: () ->
    super()

    card = @getCard()
    ownerId = card?.getOwnerId()
    delta = 0

    if ownerId?
      board = @getGameSession().getBoard()
      units = board.getUnits(true) # exclude generals? let's filter explicitly
      alliedCount = 0
      enemyCount = 0
      for unit in units
        if unit? and not unit.getIsGeneral() and unit.getIsActive()
          if unit.getOwnerId() == ownerId
            alliedCount += 1
          else
            enemyCount += 1
      delta = alliedCount - enemyCount

    if @_private.cachedManaDelta != delta
      @_private.cachedManaDelta = delta
      card?.flushCachedAttribute("manaCost")

module.exports = ModifierCostByMinionDiff
