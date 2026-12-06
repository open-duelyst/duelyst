const { execSync, spawn } = require('child_process');
const fs = require('fs');

const PID_FILE = '/tmp/bot_ladder.pid';
const LOG_FILE = '/tmp/bot_ladder.log';

const BOT_NAMES = [
  'Argeon_AI', 'ZirAn_AI', 'Kaleos_AI', 'Reva_AI', 'Zirix_AI', 'Sajj_AI',
  'Lilithe_AI', 'Cassyva_AI', 'Vaath_AI', 'Starhorn_AI', 'Faie_AI', 'Kara_AI',
  'SilverguardBot', 'SongweaverBot', 'ObelyskBot', 'ShadowCreepBot', 'GrowBot', 'WallVanarBot',
  'Sunriser_Bot', 'Backstab_Bot', 'Dervish_Bot', 'Swarm_Bot', 'Frenzy_Bot', 'Vespyr_Bot',
  'Grandmaster_A', 'Grandmaster_B', 'Grandmaster_C', 'Mythron_Bot', 'Shimzar_Bot', 'Vetruvian_Ace'
];

function runSQL(sql) {
  return execSync(
    `docker compose exec -T db psql -U duelyst -d duelyst -t -A -F"|" -c "${sql.replace(/"/g, '\\"')}"`,
    { encoding: 'utf8' }
  ).trim();
}

function getDivision(rank) {
  if (rank === 0) return 'S-Rank ';
  if (rank <= 5) return 'Diamond';
  if (rank <= 10) return 'Gold   ';
  if (rank <= 20) return 'Silver ';
  return 'Bronze ';
}

function showLeaderboard() {
  const rows = runSQL(`
    SELECT username, COALESCE(rank, 30) AS r, COALESCE(top_rank, 30) AS tr, COALESCE(is_bot, false) AS bot
    FROM users
    ORDER BY r ASC, tr ASC, username ASC
    LIMIT 35;
  `);
  console.log('\n================ LIVE LADDER STANDINGS ================');
  console.log(' #  | Player             | Division | Rank | Best');
  console.log('----+--------------------+----------+------+-----');
  rows.split('\n').filter(Boolean).forEach((line, idx) => {
    const [name, rankStr, topRankStr, isBot] = line.split('|');
    const rank = parseInt(rankStr, 10);
    const marker = isBot === 'f' ? ' ★ YOU' : '';
    const displayName = (name + marker).slice(0, 18).padEnd(18);
    console.log(
      `${String(idx + 1).padStart(3)} | ${displayName} | ${getDivision(rank)}  | ${String(rank).padStart(4)} | ${String(topRankStr).padStart(4)}`
    );
  });
  console.log('=======================================================\n');
}

function simulateMatches(count = 3) {
  const rows = runSQL(`SELECT id, username, COALESCE(rank, 30) FROM users WHERE is_bot = true ORDER BY rank ASC;`);
  const bots = rows.split('\n').filter(Boolean).map(l => {
    const [id, username, r] = l.split('|');
    return { id, username, rank: parseInt(r, 10) };
  });
  if (bots.length < 2) return;

  for (let i = 0; i < count; i++) {
    // Match two bots within 5 spots of each other on the ladder
    const idxA = Math.floor(Math.random() * bots.length);
    const minB = Math.max(0, idxA - 5);
    const maxB = Math.min(bots.length - 1, idxA + 5);
    let idxB = minB + Math.floor(Math.random() * (maxB - minB + 1));
    if (idxB === idxA) idxB = (idxA + 1) % bots.length;

    const a = bots[idxA];
    const b = bots[idxB];
    const winner = Math.random() < 0.5 ? a : b;
    const loser = winner === a ? b : a;

    // Update ranks (floor at 0 for S-Rank, cap at 30)
    runSQL(`UPDATE users SET rank = GREATEST(0, COALESCE(rank, 30) - 1), top_rank = LEAST(COALESCE(top_rank, 30), GREATEST(0, COALESCE(rank, 30) - 1)) WHERE id = '${winner.id}';`);
    runSQL(`UPDATE users SET rank = LEAST(30, COALESCE(rank, 30) + 1) WHERE id = '${loser.id}';`);

    const msg = `[${new Date().toLocaleTimeString()}] ${winner.username} (R${winner.rank}) defeated ${loser.username} (R${loser.rank})`;
    console.log(msg);
  }
}

const cmd = process.argv[2] || 'leaderboard';

if (cmd === 'leaderboard' || cmd === 'lb') {
  showLeaderboard();
} else if (cmd === 'simulate') {
  simulateMatches(parseInt(process.argv[3] || '10', 10));
  showLeaderboard();
} else if (cmd === 'loop') {
  const intervalSec = parseInt(process.argv[3] || '60', 10);
  console.log(`Auto Bot Ladder started: 3 bot matches every ${intervalSec}s...`);
  simulateMatches(3);
  setInterval(() => simulateMatches(3), intervalSec * 1000);
} else if (cmd === 'start') {
  const intervalSec = process.argv[3] || '60';
  const out = fs.openSync(LOG_FILE, 'a');
  const child = spawn('node', [__filename, 'loop', intervalSec], {
    detached: true,
    stdio: ['ignore', out, out]
  });
  fs.writeFileSync(PID_FILE, String(child.pid));
  child.unref();
  console.log(`Auto Bot Ladder running in background (PID ${child.pid})! Bots play 3 matches every ${intervalSec}s.`);
} else if (cmd === 'stop') {
  if (fs.existsSync(PID_FILE)) {
    const pid = parseInt(fs.readFileSync(PID_FILE, 'utf8'), 10);
    try { process.kill(pid); } catch (e) {}
    fs.unlinkSync(PID_FILE);
    console.log('Auto Bot Ladder stopped.');
  } else {
    console.log('Auto Bot Ladder is not running.');
  }
} else if (cmd === 'log') {
  if (fs.existsSync(LOG_FILE)) {
    console.log(fs.readFileSync(LOG_FILE, 'utf8').split('\n').slice(-15).join('\n'));
  } else {
    console.log('No bot match logs yet.');
  }
}
