require 'coffeescript/register'
fs = require 'fs'
_ = require 'underscore'
moment = require 'moment'
GameSession = require '../app/sdk/gameSession'
GameSetup = require '../app/sdk/gameSetup'
GameType = require '../app/sdk/gameType'
GameFormat = require '../app/sdk/gameFormat'
FactionFactory = require '../app/sdk/cards/factionFactory'
UsableDecks = require '../server/ai/decks/usable_decks'
StarterAI = require '../server/ai/starter_ai'
generatePushId = require '../app/common/generate_push_id'
knex = require '../server/lib/data_access/knex'
{version} = require '../version'

runMatch = () ->
  knex('users').where('is_bot', true).orderByRaw('random()').limit(2).select('id', 'username', 'rank')
  .then (bots) ->
    if bots.length < 2
      throw new Error('Need at least 2 bots in DB')

    [bot1, bot2] = bots
    factions = [1, 2, 3, 4, 5, 6]
    f1 = _.sample(factions)
    f2 = _.sample(factions)
    g1 = _.sample(FactionFactory.generalIdsForFaction(f1).slice(0, 2))
    g2 = _.sample(FactionFactory.generalIdsForFaction(f2).slice(0, 2))
    deck1 = UsableDecks.getAutomaticUsableDeck(g1, 0.8, 10)
    deck2 = UsableDecks.getAutomaticUsableDeck(g2, 0.8, 10)

    gs = GameSession.create()
    gs.gameType = GameType.Ranked
    gs.gameFormat = GameFormat.Legacy
    gs.version = version
    gs.setIsRunningAsAuthoritative(true)
    GameSetup.setupNewSession(
      gs,
      { userId: bot1.id, name: bot1.username, deck: deck1 },
      { userId: bot2.id, name: bot2.username, deck: deck2 }
    )
    gameId = generatePushId()
    gs.gameId = gameId

    ai1 = new StarterAI(gs, bot1.id, 0.8)
    ai2 = new StarterAI(gs, bot2.id, 0.8)

    # Both bots draw their starting hands to start the match
    gs.executeAction(gs.getPlayerById(bot1.id).actionDrawStartingHand([]))
    gs.executeAction(gs.getPlayerById(bot2.id).actionDrawStartingHand([]))

    # Play out the match turn by turn
    steps = 0
    while not gs.isOver() and steps < 500
      steps++
      currentPlayerId = gs.getCurrentPlayerId()
      ai = if currentPlayerId == bot1.id then ai1 else ai2
      action = ai.nextAction()
      if action?
        gs.executeAction(action)
      else
        gs.executeAction(gs.actionEndTurn())

    winnerId = gs.getWinnerId() || bot1.id
    loserId = if winnerId == bot1.id then bot2.id else bot1.id
    p1Hp = gs.getGeneralForPlayer1()?.getHP() || 0
    p2Hp = gs.getGeneralForPlayer2()?.getHP() || 0
    rank1 = bot1.rank || 20

    # Save replay JSON locally
    fs.writeFileSync("/duelyst/local_replays/#{gameId}.json", gs.serializeToJSON(gs))
    fs.writeFileSync("/duelyst/local_replays/#{gameId}_ui.json", "[]")

    # Insert into Postgres games table so Watch tab picks it up
    knex('games').insert({
      id: gameId
      type: 'ranked'
      version: version
      status: 2
      winner_id: winnerId
      is_conceded: false
      is_bot_game: false
      duration: 180
      created_at: moment.utc().toDate()
      ended_at: moment.utc().toDate()
      player_1_id: bot1.id
      player_1_faction_id: f1
      player_1_general_id: g1
      player_1_rank: rank1
      player_1_health: Math.max(0, p1Hp)
      player_1_deck: _.map(deck1, (c) -> c.id)
      player_2_id: bot2.id
      player_2_faction_id: f2
      player_2_general_id: g2
      player_2_rank: rank1
      player_2_health: Math.max(0, p2Hp)
      player_2_deck: _.map(deck2, (c) -> c.id)
    }).then () ->
      Promise.all([
        knex('users').where('id', winnerId).update({ rank: knex.raw('GREATEST(0, COALESCE(rank, 30) - 1)') })
        knex('users').where('id', loserId).update({ rank: knex.raw('LEAST(30, COALESCE(rank, 30) + 1)') })
      ])
    .then () ->
      console.log("SUCCESS! Saved watchable match #{gameId}: #{bot1.username} vs #{bot2.username} (Winner: #{if winnerId == bot1.id then bot1.username else bot2.username}, #{steps} actions)")
      process.exit(0)
  .catch (err) ->
    console.error("Match error:", err)
    process.exit(1)

runMatch()
