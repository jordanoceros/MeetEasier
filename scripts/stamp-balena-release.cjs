// Date the balena release in the rooms' time zone, independently of npm versions.
const fs = require('node:fs');
const path = require('node:path');

function releaseVersion(date) {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'America/New_York', year: 'numeric', month: 'numeric'
  }).formatToParts(date);
  const { year, month } = Object.fromEntries(parts.map(p => [p.type, p.value]));
  return year + '.' + Number(month) + '.0';
}

function stamp(source, date) {
  const field = /^version:[ \t]*\d+\.\d+\.\d+[ \t]*$/gm;
  if (source.match(field)?.length !== 1) throw new Error('Expected one balena.yml version');
  return source.replace(field, 'version: ' + releaseVersion(date));
}

if (require.main === module) {
  const manifest = path.resolve(__dirname, '..', 'balena.yml');
  const source = fs.readFileSync(manifest, 'utf8');
  const now = new Date();
  const updated = stamp(source, now);
  if (source !== updated) fs.writeFileSync(manifest, updated);
  console.log('MeetEasier balena release ' + releaseVersion(now));
}

module.exports = { releaseVersion, stamp };
