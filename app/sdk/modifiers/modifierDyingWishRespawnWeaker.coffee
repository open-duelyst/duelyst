CONFIG = require 'app/common/config'
Modifier = require './modifier'
ModifierDyingWish = require './modifierDyingWish'
PlayCardSilentlyAction = require 'app/sdk/actions/playCardSilentlyAction'

class ModifierDyingWishRespawnWeaker extends ModifierDyingWish

  type: "ModifierDyingWishRespawnWeaker"
  @type: "ModifierDyingWishRespawnWeaker"

  @modifierName: "Dying Wish"
  @description: "Respawn with -1/-1."

  penalty: 0
  fxResource: ["FX.Modifiers.ModifierDyingWish", "FX.Modifiers.ModifierGenericSpawn"]

  @createContextObject: (penalty = 0, options) ->
    contextObject = super(options)
    contextObject.penalty = penalty
    return contextObject

  onDyingWish: (action) ->
    super(action)

    if @getGameSession().getIsRunningAsAuthoritative()
      card = @getCard()
      nextPenalty = (@penalty or 0) + 1
      # Stop respawning once stats would drop to 0/0 or below
      if (card.getBaseAtk() - nextPenalty) <= 0 or (card.getBaseMaxHP() - nextPenalty) <= 0
        return

      ownerId = card.getOwnerId()
      pos = card.getPosition()

      statDebuff = Modifier.createContextObjectWithAttributeBuffs(-nextPenalty, -nextPenalty)
      statDebuff.appliedName = "Hollowed (-#{nextPenalty}/-#{nextPenalty})"
      statDebuff.isRemovable = true

      nextRespawn = ModifierDyingWishRespawnWeaker.createContextObject(nextPenalty)

      cardData =
        id: card.getBaseCardId()
        additionalInherentModifiersContextObjects: [statDebuff, nextRespawn]

      spawnAction = new PlayCardSilentlyAction(@getGameSession(), ownerId, pos.x, pos.y, cardData)
      spawnAction.setSource(card)
      @getGameSession().executeAction(spawnAction)

module.exports = ModifierDyingWishRespawnWeaker
