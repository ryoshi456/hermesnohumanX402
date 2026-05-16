import winston from "winston";
const { combine, timestamp, printf, colorize } = winston.format;

const fmt = printf(({ level, message, timestamp }) =>
  `${new Date(timestamp).toISOString().slice(11, 23)} ${level}: ${message}`
);

export const Logger = winston.createLogger({
  level:   process.env.LOG_LEVEL ?? "info",
  format:  combine(colorize(), timestamp(), fmt),
  transports: [new winston.transports.Console()],
});
