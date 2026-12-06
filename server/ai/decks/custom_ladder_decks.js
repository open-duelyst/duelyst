const Cards = require('app/sdk/cards/cardsLookupComplete');

// Helper to build a 39-card list safely (skips any undefined card IDs)
function buildDeck(entries) {
  const deck = [];
  for (const [cardId, count] of entries) {
    if (!cardId) continue;
    for (let i = 0; i < count; i++) {
      deck.push({ id: cardId });
    }
  }
  return deck;
}

const ARCHETYPES = {
  // === LYONAR ===
  lyonar_tempo: {
    name: 'Tempo Lyonar',
    generalId: Cards.Faction1.General, // Argeon Highmayne
    cards: buildDeck([
      [Cards.Faction1.WindbladeAdept, 3],
      [Cards.Faction1.SilverguardKnight, 3],
      [Cards.Faction1.Sunriser, 3],
      [Cards.Faction1.IroncliffeGuardian, 3],
      [Cards.Faction1.ArclyteSentinel, 3],
      [Cards.Spell.Tempest, 3],
      [Cards.Spell.Martyrdom, 3],
      [Cards.Spell.HolyImmolation, 3],
      [Cards.Spell.DivineBond, 3],
      [Cards.Spell.WarSurge, 2],
      [Cards.Artifact.ArclyteRegalia, 2],
      [Cards.Neutral.HealingMystic, 3],
      [Cards.Neutral.EmeraldRejuvenator, 3],
      [Cards.Neutral.PrimusFist, 2],
    ]),
  },
  lyonar_heal: {
    name: 'Heal Lyonar',
    generalId: Cards.Faction1.AltGeneral, // Zir'an Sunforge
    cards: buildDeck([
      [Cards.Faction1.SilverguardKnight, 3],
      [Cards.Faction1.Sunriser, 3],
      [Cards.Faction1.Lightchaser, 3],
      [Cards.Faction1.IroncliffeGuardian, 3],
      [Cards.Faction1.SuntideMaiden, 3],
      [Cards.Spell.SundropElixir, 3],
      [Cards.Spell.HolyImmolation, 3],
      [Cards.Spell.Martyrdom, 3],
      [Cards.Spell.Tempest, 2],
      [Cards.Spell.CircleLife, 2],
      [Cards.Artifact.ArclyteRegalia, 2],
      [Cards.Neutral.HealingMystic, 3],
      [Cards.Neutral.EmeraldRejuvenator, 3],
      [Cards.Neutral.SaberspineTiger, 3],
    ]),
  },

  // === SONGHAI ===
  songhai_backstab: {
    name: 'Backstab Songhai',
    generalId: Cards.Faction2.General, // Kaleos Xaan
    cards: buildDeck([
      [Cards.Faction2.KaidoAssassin, 3],
      [Cards.Faction2.GoreHorn, 3],
      [Cards.Faction2.LanternFox, 3],
      [Cards.Faction2.ChakriAvatar, 3],
      [Cards.Faction2.ScarletViper, 2],
      [Cards.Spell.InnerFocus, 3],
      [Cards.Spell.MistDragonSeal, 3],
      [Cards.Spell.KillingEdge, 3],
      [Cards.Spell.PhoenixFire, 3],
      [Cards.Spell.OnyxBearSeal, 2],
      [Cards.Spell.SpiralTechnique, 2],
      [Cards.Artifact.MaskOfShadows, 2],
      [Cards.Neutral.SaberspineTiger, 3],
      [Cards.Neutral.HealingMystic, 2],
      [Cards.Neutral.PrimusFist, 2],
    ]),
  },
  songhai_spell: {
    name: 'Spellhai',
    generalId: Cards.Faction2.AltGeneral, // Reva Eventide
    cards: buildDeck([
      [Cards.Faction2.ChakriAvatar, 3],
      [Cards.Faction2.LanternFox, 3],
      [Cards.Faction2.FourWindsMagi, 3],
      [Cards.Faction2.Heartseeker, 3],
      [Cards.Spell.PhoenixFire, 3],
      [Cards.Spell.InnerFocus, 3],
      [Cards.Spell.HeavenEclipse, 3],
      [Cards.Spell.GhostLightning, 2],
      [Cards.Spell.OnyxBearSeal, 3],
      [Cards.Spell.SpiralTechnique, 2],
      [Cards.Spell.TwinStrike, 3],
      [Cards.Spell.KillingEdge, 3],
      [Cards.Neutral.Manaforger, 3],
      [Cards.Neutral.SaberspineTiger, 2],
    ]),
  },

  // === VETRUVIAN ===
  vetruvian_dervish: {
    name: 'Dervish Vetruvian',
    generalId: Cards.Faction3.General, // Zirix Starstrider
    cards: buildDeck([
      [Cards.Faction3.EtherealObelysk, 3],
      [Cards.Faction3.FireblazeObelysk, 3],
      [Cards.Faction3.Dunecaster, 3],
      [Cards.Faction3.Pyromancer, 3],
      [Cards.Faction3.AymaraHealer, 3],
      [Cards.Faction3.OrbWeaver, 3],
      [Cards.Spell.ScionsFirstWish, 3],
      [Cards.Spell.ScionsSecondWish, 3],
      [Cards.Spell.ScionsThirdWish, 2],
      [Cards.Spell.RashaCurse, 3],
      [Cards.Spell.StarsFury, 2],
      [Cards.Spell.EntropicDecay, 2],
      [Cards.Neutral.HealingMystic, 3],
      [Cards.Neutral.SaberspineTiger, 3],
    ]),
  },
  vetruvian_artifact: {
    name: 'Artifact Vetruvian',
    generalId: Cards.Faction3.AltGeneral, // Scioness Sajj
    cards: buildDeck([
      [Cards.Faction3.Pyromancer, 3],
      [Cards.Faction3.Dunecaster, 3],
      [Cards.Faction3.AymaraHealer, 3],
      [Cards.Faction3.PortalGuardian, 3],
      [Cards.Artifact.StaffOfYKir, 3],
      [Cards.Artifact.WildfireAnkh, 3],
      [Cards.Artifact.Hexblade, 3],
      [Cards.Spell.AurorasTears, 2],
      [Cards.Spell.ScionsFirstWish, 3],
      [Cards.Spell.RashaCurse, 3],
      [Cards.Spell.EntropicDecay, 2],
      [Cards.Neutral.HealingMystic, 3],
      [Cards.Neutral.EmeraldRejuvenator, 3],
      [Cards.Neutral.SaberspineTiger, 2],
    ]),
  },

  // === ABYSSIAN ===
  abyssian_swarm: {
    name: 'Swarm Abyssian',
    generalId: Cards.Faction4.General, // Lilithe Blightchaser
    cards: buildDeck([
      [Cards.Faction4.BloodmoonPriestess, 3],
      [Cards.Faction4.ShadowWatcher, 3],
      [Cards.Faction4.GloomChaser, 3],
      [Cards.Faction4.SpectralRevenant, 3],
      [Cards.Faction4.VorpalReaver, 2],
      [Cards.Spell.WraithlingSwarm, 3],
      [Cards.Spell.SoulshatterPact, 3],
      [Cards.Spell.DeathfireCrescendo, 2],
      [Cards.Spell.DarkTransformation, 2],
      [Cards.Spell.DaemonicLure, 3],
      [Cards.Spell.RitualBanishing, 3],
      [Cards.Artifact.HornOfTheForsaken, 2],
      [Cards.Neutral.HealingMystic, 3],
      [Cards.Neutral.PrimusFist, 2],
      [Cards.Neutral.SaberspineTiger, 2],
    ]),
  },
  abyssian_creep: {
    name: 'Creep Abyssian',
    generalId: Cards.Faction4.AltGeneral, // Cassyva Soulreaper
    cards: buildDeck([
      [Cards.Faction4.AbyssalCrawler, 3],
      [Cards.Faction4.AbyssalJuggernaut, 3],
      [Cards.Faction4.ShadowDancer, 3],
      [Cards.Faction4.SpectralRevenant, 3],
      [Cards.Faction4.ReaperNineMoons, 3],
      [Cards.Spell.ShadowNova, 3],
      [Cards.Spell.DaemonicLure, 3],
      [Cards.Spell.DarkTransformation, 3],
      [Cards.Spell.BreathOfTheUnborn, 2],
      [Cards.Spell.GraspOfAgony, 3],
      [Cards.Artifact.SpectralBlade, 3],
      [Cards.Neutral.HealingMystic, 3],
      [Cards.Neutral.EmeraldRejuvenator, 2],
      [Cards.Neutral.SaberspineTiger, 2],
    ]),
  },

  // === MAGMAR ===
  magmar_midrange: {
    name: 'Midrange Magmar',
    generalId: Cards.Faction5.General, // Vaath the Immortal
    cards: buildDeck([
      [Cards.Faction5.YoungSilithar, 3],
      [Cards.Faction5.VeteranSilithar, 3],
      [Cards.Faction5.SilitharElder, 2],
      [Cards.Faction5.MakantorWarbeast, 3],
      [Cards.Faction5.Elucidator, 3],
      [Cards.Faction5.EarthWalker, 2],
      [Cards.Spell.NaturalSelection, 3],
      [Cards.Spell.PlasmaStorm, 3],
      [Cards.Spell.EggMorph, 3],
      [Cards.Spell.FlashReincarnation, 3],
      [Cards.Spell.GreaterFortitude, 3],
      [Cards.Artifact.AdamantiteClaws, 2],
      [Cards.Neutral.HealingMystic, 3],
      [Cards.Neutral.EmeraldRejuvenator, 3],
    ]),
  },
  magmar_aggro: {
    name: 'Aggro Magmar',
    generalId: Cards.Faction5.AltGeneral, // Starhorn the Seeker
    cards: buildDeck([
      [Cards.Faction5.YoungSilithar, 3],
      [Cards.Faction5.Elucidator, 3],
      [Cards.Faction5.MakantorWarbeast, 3],
      [Cards.Faction5.Vindicator, 3],
      [Cards.Faction5.Phalanxar, 3],
      [Cards.Spell.GreaterFortitude, 3],
      [Cards.Spell.FlashReincarnation, 3],
      [Cards.Spell.NaturalSelection, 3],
      [Cards.Spell.DiretideFrenzy, 3],
      [Cards.Spell.Amplification, 2],
      [Cards.Artifact.AdamantiteClaws, 2],
      [Cards.Neutral.SaberspineTiger, 3],
      [Cards.Neutral.FlamebloodWarlock, 3],
      [Cards.Neutral.PrimusFist, 2],
    ]),
  },

  // === VANAR ===
  vanar_tempo: {
    name: 'Tempo Vanar',
    generalId: Cards.Faction6.General, // Faie Bloodwing
    cards: buildDeck([
      [Cards.Faction6.CrystalCloaker, 3],
      [Cards.Faction6.FenrirWarmaster, 3],
      [Cards.Faction6.Razorback, 3],
      [Cards.Faction6.SnowChaser, 3],
      [Cards.Faction6.HearthSister, 3],
      [Cards.Spell.ChromaticCold, 3],
      [Cards.Spell.AspectOfTheFox, 3],
      [Cards.Spell.HailstonePrison, 3],
      [Cards.Spell.Cryogenesis, 3],
      [Cards.Spell.FlashFreeze, 2],
      [Cards.Artifact.Snowpiercer, 2],
      [Cards.Neutral.HealingMystic, 3],
      [Cards.Neutral.SaberspineTiger, 3],
      [Cards.Neutral.PrimusFist, 2],
    ]),
  },
  vanar_wall: {
    name: 'Control Vanar',
    generalId: Cards.Faction6.AltGeneral, // Kara Winterblade
    cards: buildDeck([
      [Cards.Faction6.FenrirWarmaster, 3],
      [Cards.Faction6.HearthSister, 3],
      [Cards.Faction6.Razorback, 3],
      [Cards.Faction6.DraugarLord, 2],
      [Cards.Faction6.ArcticDisplacer, 2],
      [Cards.Spell.BonechillBarrier, 3],
      [Cards.Spell.GravityWell, 3],
      [Cards.Spell.ChromaticCold, 3],
      [Cards.Spell.AspectOfTheFox, 3],
      [Cards.Spell.HailstonePrison, 3],
      [Cards.Spell.Avalanche, 2],
      [Cards.Neutral.SaberspineTiger, 3],
      [Cards.Neutral.HealingMystic, 3],
      [Cards.Neutral.EmeraldRejuvenator, 3],
    ]),
  },
};

const ARCHETYPE_KEYS = Object.keys(ARCHETYPES);

// Export decks in UsableDecks format: { deckId: [ {id}, ... ] }
const decks = {};
for (const key of ARCHETYPE_KEYS) {
  decks[key] = ARCHETYPES[key].cards;
}

// Deterministically assign each bot (by botId or username) to one of the 12 archetypes
function getArchetypeForBot(botId) {
  let hash = 0;
  const str = String(botId || '');
  for (let i = 0; i < str.length; i++) {
    hash = ((hash << 5) - hash) + str.charCodeAt(i);
    hash |= 0;
  }
  const key = ARCHETYPE_KEYS[Math.abs(hash) % ARCHETYPE_KEYS.length];
  return {
    deckId: key,
    name: ARCHETYPES[key].name,
    generalId: ARCHETYPES[key].generalId,
  };
}

module.exports = {
  ARCHETYPES,
  decks,
  getArchetypeForBot,
};
