EndTurnAction = require 'app/sdk/actions/endTurnAction'
PlayCardFromHandAction = require 'app/sdk/actions/playCardFromHandAction'
CardType = require 'app/sdk/cards/cardType'
# Custom Duelyst 2 Balance Patch Modifiers
CONFIG = require 'app/common/config'
Modifier = require './modifier'
ModifierTakeDamageWatch = require './modifierTakeDamageWatch'
ModifierEndTurnWatch = require './modifierEndTurnWatch'
ModifierStartTurnWatch = require './modifierStartTurnWatch'
ModifierMyAttackWatch = require './modifierMyAttackWatch'
ModifierDealDamageWatch = require './modifierDealDamageWatch'
ModifierOpeningGambit = require './modifierOpeningGambit'
ModifierDyingWish = require './modifierDyingWish'
ModifierManaCostChange = require './modifierManaCostChange'
DamageAction = require 'app/sdk/actions/damageAction'
HealAction = require 'app/sdk/actions/healAction'
KillAction = require 'app/sdk/actions/killAction'
AttackAction = require 'app/sdk/actions/attackAction'
PlayCardSilentlyAction = require 'app/sdk/actions/playCardSilentlyAction'
SwapUnitsAction = require 'app/sdk/actions/swapUnitsAction'
DrawCardAction = require 'app/sdk/actions/drawCardAction'
UtilsGameSession = require 'app/common/utils/utils_game_session'

# 1. Prevent all healing (Deathblighter)
class ModifierPreventAllHealing extends Modifier
  type: "ModifierPreventAllHealing"
  @type: "ModifierPreventAllHealing"
  @modifierName: "Prevent Healing"
  @description: "Prevent all healing."
  activeInHand: false
  activeInDeck: false
  activeInSignatureCards: false
  activeOnBoard: true
  onValidateAction: (event) ->
    a = event.action
    if a instanceof HealAction and a.getIsValid()
      @invalidateAction(a, a.getTargetPosition(), "Healing is prevented!")

# 2. Cannot be attacked while at full Health (Sand Burrower)
class ModifierUntargetableAtFullHP extends Modifier
  type: "ModifierUntargetableAtFullHP"
  @type: "ModifierUntargetableAtFullHP"
  @modifierName: "Burrowed"
  @description: "This cannot be attacked while at full Health."
  onValidateAction: (event) ->
    a = event.action
    card = @getCard()
    if card? and card.getDamage() == 0 and a instanceof AttackAction and a.getIsValid() and a.getTarget() == card
      @invalidateAction(a, card.getPosition(), "Cannot be attacked at full Health!")

# 3. End of turn: if unspent mana, gain +1/+2 (Recombobulus)
class ModifierEndTurnUnspentManaBuff extends ModifierEndTurnWatch
  type: "ModifierEndTurnUnspentManaBuff"
  @type: "ModifierEndTurnUnspentManaBuff"
  @description: "At the end of your turn, if you have any unspent mana, this gains +1/+2."
  onTurnWatch: (action) ->
    card = @getCard()
    owner = card?.getOwner()
    if card? and owner? and (owner.getLastRemainingMana() > 0 or owner.getRemainingMana() > 0)
      buff = Modifier.createContextObjectWithAttributeBuffs(1, 2)
      buff.appliedName = "Recombobulated"
      @getGameSession().applyModifierContextObject(buff, card)

# 4. When a minion damages this, destroy that minion (Golden Mantella)
class ModifierTakeDamageDestroyMinion extends ModifierTakeDamageWatch
  type: "ModifierTakeDamageDestroyMinion"
  @type: "ModifierTakeDamageDestroyMinion"
  @description: "When a minion damages this, destroy that minion."
  onDamageTaken: (action) ->
    source = action.getSource()
    if source? and source.getIsActive() and not source.getIsGeneral()
      killAction = new KillAction(@getGameSession())
      killAction.setOwnerId(@getCard().getOwnerId())
      killAction.setSource(@getCard())
      killAction.setTarget(source)
      @getGameSession().executeAction(killAction)

# 5. Start of each turn: switch positions of both Generals (Astral Crusader)
class ModifierStartTurnSwapGenerals extends ModifierStartTurnWatch
  type: "ModifierStartTurnSwapGenerals"
  @type: "ModifierStartTurnSwapGenerals"
  @description: "At the start of each turn, switch the positions of both Generals."
  onTurnWatch: (action) ->
    g1 = @getGameSession().getGeneralForPlayer1()
    g2 = @getGameSession().getGeneralForPlayer2()
    if g1? and g2?
      swap = new SwapUnitsAction(@getGameSession())
      swap.setOwnerId(@getCard().getOwnerId())
      swap.setSource(g1)
      swap.setTarget(g2)
      @getGameSession().executeAction(swap)

# 6. Excess combat damage to enemy General (War Talon)
class ModifierOverwhelm extends ModifierDealDamageWatch
  type: "ModifierOverwhelm"
  @type: "ModifierOverwhelm"
  @description: "Excess combat damage to enemy minions is dealt to the enemy General."
  onDealDamage: (action) ->
    target = action.getTarget()
    if target? and not target.getIsGeneral() and target.getOwnerId() != @getCard().getOwnerId()
      excess = action.getTotalDamageAmount() - (target.getHP() + action.getTotalDamageAmount())
      if target.getHP() < 0
        overflow = Math.abs(target.getHP())
        enemyGen = @getGameSession().getGeneralForOpponentOfPlayerId(@getCard().getOwnerId())
        if enemyGen? and overflow > 0
          dmg = new DamageAction(@getGameSession())
          dmg.setOwnerId(@getCard().getOwnerId())
          dmg.setSource(@getCard())
          dmg.setTarget(enemyGen)
          dmg.setDamageAmount(overflow)
          @getGameSession().executeAction(dmg)

# 7. When this attacks, draw a card at end of turn (Widowmaker)
class ModifierAttackDrawEndTurn extends ModifierMyAttackWatch
  type: "ModifierAttackDrawEndTurn"
  @type: "ModifierAttackDrawEndTurn"
  @description: "When this attacks, draw a card at the end of your turn."
  onMyAttackWatch: (action) ->
    gen = @getGameSession().getGeneralForPlayerId(@getCard().getOwnerId())
    if gen?
      @getGameSession().applyModifierContextObject(ModifierEndTurnDrawOnce.createContextObject(), gen)

# 8. Opening Gambit: gain Attack equal to highest Attack among allies (Mogwai)
class ModifierOGCopyHighestAllyAtk extends ModifierOpeningGambit
  type: "ModifierOGCopyHighestAllyAtk"
  @type: "ModifierOGCopyHighestAllyAtk"
  @description: "Opening Gambit: This gains Attack equal to the highest Attack among allies."
  onOpeningGambit: () ->
    units = @getGameSession().getBoard().getFriendlyEntitiesForEntity(@getCard())
    maxAtk = 0
    for u in units
      if u != @getCard() and u.getAtk() > maxAtk
        maxAtk = u.getAtk()
    if maxAtk > 0
      buff = Modifier.createContextObjectWithAttributeBuffs(maxAtk, 0)
      buff.appliedName = "Mimicked Strength"
      @getGameSession().applyModifierContextObject(buff, @getCard())

# 9. Opening Gambit: +0/+1 for each nearby enemy (Sworn Defender)
class ModifierOGHealthPerNearbyEnemy extends ModifierOpeningGambit
  type: "ModifierOGHealthPerNearbyEnemy"
  @type: "ModifierOGHealthPerNearbyEnemy"
  @description: "Opening Gambit: This gains +0/+1 for each nearby enemy."
  onOpeningGambit: () ->
    enemies = @getGameSession().getBoard().getEnemyEntitiesAroundEntity(@getCard())
    if enemies.length > 0
      buff = Modifier.createContextObjectWithAttributeBuffs(0, enemies.length)
      buff.appliedName = "Sworn Bulwark"
      @getGameSession().applyModifierContextObject(buff, @getCard())

# 10. When this attacks an enemy, deal 3 damage to enemies nearby that enemy (Storm Aratha)
class ModifierAttackSplash3 extends ModifierMyAttackWatch
  type: "ModifierAttackSplash3"
  @type: "ModifierAttackSplash3"
  @description: "When this attacks an enemy, deal 3 damage to enemies nearby that enemy."
  onMyAttackWatch: (action) ->
    target = action.getTarget()
    if target?
      nearby = @getGameSession().getBoard().getFriendlyEntitiesAroundEntity(target)
      for e in nearby
        dmg = new DamageAction(@getGameSession())
        dmg.setOwnerId(@getCard().getOwnerId())
        dmg.setSource(@getCard())
        dmg.setTarget(e)
        dmg.setDamageAmount(3)
        @getGameSession().executeAction(dmg)

module.exports =
  ModifierPreventAllHealing: ModifierPreventAllHealing
  ModifierUntargetableAtFullHP: ModifierUntargetableAtFullHP
  ModifierEndTurnUnspentManaBuff: ModifierEndTurnUnspentManaBuff
  ModifierTakeDamageDestroyMinion: ModifierTakeDamageDestroyMinion
  ModifierStartTurnSwapGenerals: ModifierStartTurnSwapGenerals
  ModifierOverwhelm: ModifierOverwhelm
  ModifierAttackDrawEndTurn: ModifierAttackDrawEndTurn
  ModifierOGCopyHighestAllyAtk: ModifierOGCopyHighestAllyAtk
  ModifierOGHealthPerNearbyEnemy: ModifierOGHealthPerNearbyEnemy
  ModifierAttackSplash3: ModifierAttackSplash3

# 11. After this takes damage, summon an exact copy nearby (Carcynus)
class ModifierTakeDamageCloneExact extends ModifierTakeDamageWatch
  type: "ModifierTakeDamageCloneExact"
  @type: "ModifierTakeDamageCloneExact"
  @description: "After this takes damage, summon an exact copy of it on a random nearby space."
  onDamageTaken: (action) ->
    card = @getCard()
    if card? and card.getHP() > 0 and @getGameSession().getIsRunningAsAuthoritative()
      spawnLocations = UtilsGameSession.getRandomSmartSpawnPositionsFromPattern(@getGameSession(), card.getPosition(), CONFIG.PATTERN_3x3, card, card, 1)
      if spawnLocations? and spawnLocations.length > 0
        cloneData = if card.createCloneCardData? then card.createCloneCardData() else card.createNewCardData()
        spawnAction = new PlayCardSilentlyAction(@getGameSession(), card.getOwnerId(), spawnLocations[0].x, spawnLocations[0].y, cloneData)
        spawnAction.setSource(card)
        @getGameSession().executeAction(spawnAction)

module.exports.ModifierTakeDamageCloneExact = ModifierTakeDamageCloneExact

# 12. Thorn Needler: When this takes damage, gain +2/+0
class ModifierTakeDamageBuffAtk2 extends ModifierTakeDamageWatch
  type: "ModifierTakeDamageBuffAtk2"
  @type: "ModifierTakeDamageBuffAtk2"
  @description: "When this takes damage, it gains +2/+0."
  onDamageTaken: (action) ->
    buff = Modifier.createContextObjectWithAttributeBuffs(2, 0)
    buff.appliedName = "Needler Thorns"
    @getGameSession().applyModifierContextObject(buff, @getCard())

# 13. Ash Mephyt: +1/+0 for each nearby ally
class ModifierAuraAtkPerNearbyAlly extends Modifier
  type: "ModifierAuraAtkPerNearbyAlly"
  @type: "ModifierAuraAtkPerNearbyAlly"
  @description: "This has +1/+0 for each nearby ally."
  getAttributeBuffs: () ->
    card = @getCard()
    if card? and card.getIsActive()
      allies = @getGameSession().getBoard().getFriendlyEntitiesAroundEntity(card)
      return { atk: allies.length }
    return { atk: 0 }

# 14. Primus Fist: Opening Gambit: Give nearby allied minions +1/+0
class ModifierOGBuffNearbyAlliesAtk1 extends ModifierOpeningGambit
  type: "ModifierOGBuffNearbyAlliesAtk1"
  @type: "ModifierOGBuffNearbyAlliesAtk1"
  @description: "Opening Gambit: Give nearby allied minions +1/+0."
  onOpeningGambit: () ->
    allies = @getGameSession().getBoard().getFriendlyEntitiesAroundEntity(@getCard())
    for a in allies
      if not a.getIsGeneral()
        buff = Modifier.createContextObjectWithAttributeBuffs(1, 0)
        buff.appliedName = "Primus Might"
        @getGameSession().applyModifierContextObject(buff, a)

# 15. Blaze Hound: Costs 1 less if enemy General took damage this turn
class ModifierCostLessIfEnemyGeneralDamaged extends Modifier
  type: "ModifierCostLessIfEnemyGeneralDamaged"
  @type: "ModifierCostLessIfEnemyGeneralDamaged"
  @description: "This card costs 1 less to play if the enemy General took damage this turn."
  activeInHand: true
  activeInDeck: true
  activeOnBoard: false
  triggeredThisTurn: false
  onAction: (e) ->
    super(e)
    a = e.action
    card = @getCard()
    if not card? then return
    if a instanceof EndTurnAction
      @triggeredThisTurn = false
    else if not @triggeredThisTurn and a instanceof DamageAction and a.getTotalDamageAmount() > 0
      enemyGen = @getGameSession().getGeneralForOpponentOfPlayerId(card.getOwnerId())
      if enemyGen? and a.getTarget() == enemyGen
        @triggeredThisTurn = true
        if @getGameSession().getIsRunningAsAuthoritative()
          buff = ModifierManaCostChange.createContextObject(-1)
          buff.durationEndTurn = 1
          @getGameSession().applyModifierContextObject(buff, card)

# 16. Jade Monk: Costs 1 less for each spell you played this turn
class ModifierCostLessPerSpellThisTurn extends Modifier
  type: "ModifierCostLessPerSpellThisTurn"
  @type: "ModifierCostLessPerSpellThisTurn"
  @description: "This card costs 1 less for each spell you played this turn."
  activeInHand: true
  activeInDeck: false
  activeOnBoard: false
  onAction: (e) ->
    super(e)
    a = e.action
    card = @getCard()
    if not card? then return
    if a instanceof PlayCardFromHandAction and a.getOwnerId() == card.getOwnerId()
      played = a.getCard()
      if played? and played.getType() == CardType.Spell
        buff = ModifierManaCostChange.createContextObject(-1)
        buff.durationEndTurn = 1
        @getGameSession().applyModifierContextObject(buff, card)

module.exports.ModifierTakeDamageBuffAtk2 = ModifierTakeDamageBuffAtk2
module.exports.ModifierAuraAtkPerNearbyAlly = ModifierAuraAtkPerNearbyAlly
module.exports.ModifierOGBuffNearbyAlliesAtk1 = ModifierOGBuffNearbyAlliesAtk1
module.exports.ModifierCostLessIfEnemyGeneralDamaged = ModifierCostLessIfEnemyGeneralDamaged
module.exports.ModifierCostLessPerSpellThisTurn = ModifierCostLessPerSpellThisTurn

# 17. Ghost Lynx: Opening Gambit: Draw a card at the end of your turn
class ModifierOGDrawAtEndOfTurn extends ModifierOpeningGambit
  type: "ModifierOGDrawAtEndOfTurn"
  @type: "ModifierOGDrawAtEndOfTurn"
  @description: "Opening Gambit: Draw a card at the end of your turn."
  onOpeningGambit: () ->
    gen = @getGameSession().getGeneralForPlayerId(@getCard().getOwnerId())
    if gen?
      @getGameSession().applyModifierContextObject(ModifierEndTurnDrawOnce.createContextObject(), gen)

# 18. Sarlac the Eternal: Dying Wish: Summon a copy of this behind your General
class ModifierDyingWishSpawnBehindGeneral extends ModifierDyingWish
  type: "ModifierDyingWishSpawnBehindGeneral"
  @type: "ModifierDyingWishSpawnBehindGeneral"
  @description: "Dying Wish: Summon a copy of this behind your General."
  onDyingWish: (action) ->
    super(action)
    if @getGameSession().getIsRunningAsAuthoritative()
      card = @getCard()
      ownerId = card.getOwnerId()
      gen = @getGameSession().getGeneralForPlayerId(ownerId)
      if gen?
        dir = if gen.isOwnedByPlayer1() then -1 else 1
        pos = { x: gen.getPosition().x + dir, y: gen.getPosition().y }
        if @getGameSession().getBoard().isOnBoard(pos) and not @getGameSession().getBoard().getUnitAtPosition(pos)
          spawn = new PlayCardSilentlyAction(@getGameSession(), ownerId, pos.x, pos.y, { id: card.getBaseCardId() })
          spawn.setSource(card)
          @getGameSession().executeAction(spawn)

# 19. Maw: Opening Gambit: Deal 2 damage to a nearby ally to gain +2/+0
class ModifierOGDamageNearbyAllyForAtk2 extends ModifierOpeningGambit
  type: "ModifierOGDamageNearbyAllyForAtk2"
  @type: "ModifierOGDamageNearbyAllyForAtk2"
  @description: "Opening Gambit: Deal 2 damage to a nearby ally to gain +2/+0."
  onOpeningGambit: () ->
    card = @getCard()
    allies = @getGameSession().getBoard().getFriendlyEntitiesAroundEntity(card)
    if allies.length > 0
      target = allies[0]
      dmg = new DamageAction(@getGameSession())
      dmg.setOwnerId(card.getOwnerId())
      dmg.setSource(card)
      dmg.setTarget(target)
      dmg.setDamageAmount(2)
      @getGameSession().executeAction(dmg)
      buff = Modifier.createContextObjectWithAttributeBuffs(2, 0)
      buff.appliedName = "Maw's Hunger"
      @getGameSession().applyModifierContextObject(buff, card)

# 20. Wind Runner: After this moves or teleports, give nearby allied minions +1/+1
MoveAction = require 'app/sdk/actions/moveAction'
TeleportAction = require 'app/sdk/actions/teleportAction'
class ModifierMoveOrTeleportBuffNearby extends Modifier
  type: "ModifierMoveOrTeleportBuffNearby"
  @type: "ModifierMoveOrTeleportBuffNearby"
  @description: "After this moves or teleports, give nearby allied minions +1/+1."
  onAfterAction: (event) ->
    a = event.action
    card = @getCard()
    if card? and (a instanceof MoveAction or a instanceof TeleportAction) and a.getSource() == card
      allies = @getGameSession().getBoard().getFriendlyEntitiesAroundEntity(card)
      for ally in allies
        if not ally.getIsGeneral()
          buff = Modifier.createContextObjectWithAttributeBuffs(1, 1)
          buff.appliedName = "Wind's Blessing"
          @getGameSession().applyModifierContextObject(buff, ally)

# 21. Dreamgazer: Replace: summon directly behind your General and deal 2 damage to your General
ReplaceCardFromHandAction = require 'app/sdk/actions/replaceCardFromHandAction'
class ModifierReplaceSummonBehindGeneral extends Modifier
  type: "ModifierReplaceSummonBehindGeneral"
  @type: "ModifierReplaceSummonBehindGeneral"
  @description: "When you replace this card, summon it on the space directly behind your General and deal 2 damage to your General."
  activeInHand: true
  activeInDeck: true
  activeInSignatureCards: false
  activeOnBoard: false
  onAction: (e) ->
    super(e)
    action = e.action
    if action instanceof ReplaceCardFromHandAction and action.getOwnerId() is @getCard().getOwnerId()
      replacedCard = @getGameSession().getExistingCardFromIndexOrCreateCardFromData(action.replacedCardIndex)
      if replacedCard is @getCard()
        general = @getGameSession().getGeneralForPlayerId(@getCard().getOwnerId())
        if general?
          dir = if general.isOwnedByPlayer1() then -1 else 1
          pos = { x: general.getPosition().x + dir, y: general.getPosition().y }
          if @getGameSession().getBoard().isOnBoard(pos) and not @getGameSession().getBoard().getUnitAtPosition(pos)
            playCardAction = new PlayCardSilentlyAction(@getGameSession(), @getCard().getOwnerId(), pos.x, pos.y, @getCard().getIndex())
            @getGameSession().executeAction(playCardAction)
            damageAction = new DamageAction(@getGameSession())
            damageAction.setOwnerId(@getCard().getOwnerId())
            damageAction.setSource(@getCard())
            damageAction.setTarget(general)
            damageAction.setDamageAmount(2)
            @getGameSession().executeAction(damageAction)

module.exports.ModifierOGDrawAtEndOfTurn = ModifierOGDrawAtEndOfTurn
module.exports.ModifierDyingWishSpawnBehindGeneral = ModifierDyingWishSpawnBehindGeneral
module.exports.ModifierOGDamageNearbyAllyForAtk2 = ModifierOGDamageNearbyAllyForAtk2
module.exports.ModifierMoveOrTeleportBuffNearby = ModifierMoveOrTeleportBuffNearby
module.exports.ModifierReplaceSummonBehindGeneral = ModifierReplaceSummonBehindGeneral

# Helper: draw 1 card at the end of this turn then expire
class ModifierEndTurnDrawOnce extends ModifierEndTurnWatch
  type: "ModifierEndTurnDrawOnce"
  @type: "ModifierEndTurnDrawOnce"
  isHiddenToUI: true
  durationEndTurn: 1
  onTurnWatch: (action) ->
    if @getGameSession().getCurrentPlayerId() == @getCard().getOwnerId()
      drawAction = new DrawCardAction(@getGameSession(), @getCard().getOwnerId())
      @getGameSession().executeAction(drawAction)

module.exports.ModifierEndTurnDrawOnce = ModifierEndTurnDrawOnce
