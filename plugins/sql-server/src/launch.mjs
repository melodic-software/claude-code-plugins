import { fatalLine, main } from './main.mjs';

const exitOn = (event) => (error) => {
  process.stderr.write(`${fatalLine(event, error)}\n`);
  process.exit(1);
};

process.on('uncaughtException', exitOn('uncaught-exception'));
process.on('unhandledRejection', exitOn('unhandled-rejection'));

process.exitCode = await main();
