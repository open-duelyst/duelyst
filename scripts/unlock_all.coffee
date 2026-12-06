Promise = require 'bluebird'
knex = require '../server/lib/data_access/knex'
InventoryModule = require '../server/lib/data_access/inventory'
SDK = require '../app/sdk'

USERNAME = process.env.TARGET_USER or 'sunless'
GOLD_AMOUNT = 999999
SPIRIT_AMOUNT = 999999

knex('users').where('username', USERNAME).first('id', 'username')
.then (userRow) ->
  if not userRow?
    throw new Error("User '#{USERNAME}' not found in Postgres!")

  userId = userRow.id
  console.log "Unlocking full collection & resources for #{userRow.username} (#{userId})..."

  cards = SDK.GameSession.getCardCaches()
    .getIsCollectible(true)
    .getIsPrismatic(false)
    .getIsSkinned(false)
    .getCards()

  cardIds = []
  for card in cards
    copies = if card.getIsGeneral?() then 1 else 3
    for i in [0...copies]
      cardIds.push(card.getId())

  console.log "Granting #{cardIds.length} total cards (#{cards.length} unique), #{GOLD_AMOUNT} Gold, #{SPIRIT_AMOUNT} Spirit..."

  txPromise = knex.transaction (tx) ->
    Promise.all([
      InventoryModule.giveUserGold(txPromise, tx, userId, GOLD_AMOUNT, 'unlock_all', 'unlock_all')
      InventoryModule.giveUserSpirit(txPromise, tx, userId, SPIRIT_AMOUNT, 'unlock_all')
      InventoryModule.giveUserCards(txPromise, tx, userId, cardIds, 'unlock_all', 'unlock_all', 'unlock_all')
    ])

  return txPromise
.then () ->
  console.log "DONE! Refresh the game in your browser to see all cards, Gold, and Spirit."
  process.exit(0)
.catch (err) ->
  console.error "ERROR:", err
  process.exit(1)
