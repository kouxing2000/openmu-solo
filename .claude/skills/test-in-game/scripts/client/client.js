// Starts the client which build-scripted-client.cmd made and drives it, without the mouse, the keyboard or the whole screen.
// The window has to stay visible, but it doesn't need the focus. It has settings of its own, the ones of the player are not touched.
//   node client.js open [width height scale]     starts it and stays until it gets the command stop, so run it in the background
//   node client.js ask '{"cmd":"say","text":"/team"}' '{"cmd":"sleep","ms":3000}' '{"cmd":"picture","out":"team.jpg"}'
// PORT=44506 connects it to another server than the one of the player, e.g. the copy of the save of fight/run.sh. The client only
// takes the ports 44288 to 44543 for the first connection.
// Besides the commands of the client there are sleep, picture, record and stop. record needs ffmpeg, in PATH or named by FFMPEG,
// and films only this window: '{"cmd":"record","out":"team.mp4","seconds":20}' answers at once, the file is ready after that time. Own scripts can also require() this file and use start().
const fs = require('fs'), os = require('os'), path = require('path'), readline = require('readline');
const { spawn } = require('child_process');
const net = require('net');

const root = path.resolve(__dirname, '../../../../..');
const game = path.join(root, 'MuMain');
const built = path.join(root, 'MuMainSrc/out/build/scripted/src/Release/Main.exe');
const program = path.join(game, 'MainScripted.exe');
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

async function start({ width = 1680, height = 1050, scale = 100, settings = {} } = {}) {
  fs.copyFileSync(built, program);
  const folder = fs.mkdtempSync(path.join(os.tmpdir(), 'mu-'));
  const socket = path.join(folder, 'c.sock'), config = path.join(folder, 'config.ini');
  const values = { Width: width, Height: height, UIScalePercent: scale, RmlTheme: 'modern', Look: 'Enhanced', SoundVolume: 0, MusicVolume: 0, Language: 'Chs', ...settings };
  let text = fs.readFileSync(path.join(game, 'config.ini.template'), 'utf8');
  for (const [name, value] of Object.entries(values)) text = text.replace(new RegExp(`^${name}=.*$`, 'm'), `${name}=${value}`);
  fs.writeFileSync(config, text);

  const main = spawn(program, ['/u127.0.0.1', `/p${process.env.PORT || 44406}`], { cwd: game, env: { ...process.env, MU_CONTROL_SOCKET: socket, MU_CONFIG_PATH: config }, stdio: 'ignore' });
  // Node says that a socket file doesn't exist, but it is in the list of the folder.
  for (let i = 0; !fs.readdirSync(folder).includes('c.sock'); i++) {
    if (i > 240 || main.exitCode !== null) throw new Error('The client did not open its control socket.');
    await sleep(500);
  }

  const bridge = spawn('dotnet', ['run', path.join(__dirname, 'bridge.cs'), socket], { stdio: ['pipe', 'pipe', 'inherit'] });
  const waiting = new Map();
  let last = 0;
  readline.createInterface({ input: bridge.stdout }).on('line', line => {
    const answer = JSON.parse(line), done = waiting.get(answer.id);
    waiting.delete(answer.id);
    if (done) done(answer);
  });

  // Sends one command and gives its result. With { optional: true } an error is given back instead of thrown.
  const send = (cmd, fields = {}, { optional = false, timeout = 120000 } = {}) => new Promise((resolve, reject) => {
    const id = ++last;
    const timer = setTimeout(() => { waiting.delete(id); reject(new Error(`No answer to ${cmd}`)); }, timeout);
    waiting.set(id, answer => {
      clearTimeout(timer);
      if (answer.ok) resolve(answer.result);
      else if (optional) resolve({ error: answer.error, message: answer.message });
      else reject(new Error(`${cmd}: ${answer.error} ${answer.message}`));
    });
    bridge.stdin.write(JSON.stringify({ id, cmd, ...fields }) + '\n');
  });

  const client = {
    pid: main.pid, send, sleep,
    say: text => send('say', { text }),
    picture: file => send('screenshot', { out: path.resolve(root, file), quality: 95 }),
    record(file, seconds) {
      const film = spawn(process.env.FFMPEG || 'ffmpeg', ['-hide_banner', '-loglevel', 'error', '-y', '-f', 'gdigrab', '-draw_mouse', '0', '-framerate', '30',
        '-i', 'title=MU Online', '-t', String(seconds), '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '17', '-pix_fmt', 'yuv420p', path.resolve(root, file)],
        { stdio: ['ignore', 'inherit', 'inherit'] });
      return new Promise((resolve, reject) => {
        film.on('error', () => reject(new Error('ffmpeg was not found, set FFMPEG to its path.')));
        film.on('spawn', () => resolve({ seconds }));
      });
    },
    async stop() {
      await send('logout', {}, { optional: true }).catch(() => {});
      await send('quit', {}, { optional: true, timeout: 5000 }).catch(() => {});
      for (let i = 0; i < 20 && main.exitCode === null; i++) await sleep(500);
      if (main.exitCode === null) main.kill();
      bridge.kill();
      await sleep(500);
      fs.rmSync(folder, { recursive: true, force: true });
      fs.rmSync(program, { force: true });
    },
  };
  await send('ping');
  return client;
}

// The two sides of a named pipe: "open" keeps the client, "ask" sends it something from another terminal.
const pipe = '\\\\.\\pipe\\mu-scripted-client';

async function open(width = 1680, height = 1050, scale = 100) {
  const client = await start({ width: +width, height: +height, scale: +scale });
  const server = net.createServer(connection => {
    connection.on('error', () => {});
    readline.createInterface({ input: connection }).on('line', async line => {
      const { cmd, ...fields } = JSON.parse(line);
      let answer;
      try {
        if (cmd === 'sleep') answer = await sleep(fields.ms);
        else if (cmd === 'picture') answer = await client.picture(fields.out);
        else if (cmd === 'record') answer = await client.record(fields.out, fields.seconds);
        else if (cmd === 'stop') answer = await client.stop();
        else answer = await client.send(cmd, fields, { optional: true });
      } catch (e) { answer = { error: e.message }; }
      connection.write(JSON.stringify(answer ?? {}) + '\n');
      if (cmd === 'stop') setTimeout(() => process.exit(0), 200);
    });
  }).listen(pipe, () => console.log(`The client is open, process ${client.pid}.`));
  server.on('error', e => { console.log(e.message); process.exit(1); });
}

async function ask(...requests) {
  const connection = net.connect(pipe);
  connection.on('error', e => { console.log(`No scripted client is open: ${e.message}`); process.exit(1); });
  const answers = readline.createInterface({ input: connection })[Symbol.asyncIterator]();
  for (const request of requests) {
    connection.write(JSON.stringify(JSON.parse(request)) + '\n');
    console.log((await answers.next()).value);
  }
  connection.end();
}

module.exports = { start, sleep, root };
if (require.main === module) {
  const [mode, ...rest] = process.argv.slice(2);
  if (mode === 'open') open(...rest).catch(e => { console.log(e.message); process.exit(1); });
  else if (mode === 'ask') ask(...rest);
  else { console.log('Use open or ask, see the first lines of this file.'); process.exitCode = 2; }
}
