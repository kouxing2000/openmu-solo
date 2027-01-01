// Keeps the copy of the save and its server running, so that one can try things in it: run.sh starts this with STAY=<minutes>.
//   the test interface            port 55998, one command as JSON per line, see OpenMU/src/GameLogic/TestActors/ActorProtocolHandler.cs
//   the client                    PORT=44506 node .claude/skills/test-in-game/scripts/client/client.js open
//   the admin panel               http://localhost:8099
// It ends after that time, or as soon as the file whose name it prints exists.
const fs = require('fs'), net = require('net');
const [, , minutes, stop] = process.argv;
// The client takes only the ports 44288 to 44543 for a connect server. The one of the copy is at 45406.
net.createServer(client => {
  const server = net.connect(45406, '127.0.0.1');
  client.pipe(server).pipe(client);
  client.on('error', () => server.destroy());
  server.on('error', () => client.destroy());
}).listen(44506, '127.0.0.1', () => console.log(`READY for ${minutes} minutes. To stop it: touch ${stop}`));
setTimeout(() => process.exit(), minutes * 60000);
setInterval(() => fs.existsSync(stop) && process.exit(), 1000);
