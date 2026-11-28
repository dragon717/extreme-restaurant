// The floor contact can switch between feet (or wing tips). Register the card
// to its trunk and keep the contact separately for the planted-foot shader.
export function mapPivots(rgba, width, side, contacts, asset) {
  const columns = width / side;
  const median = values => values.sort((a, b) => a - b)[Math.floor(values.length / 2)];
  const body = contacts.map(([footX, footY], index) => {
    const x0 = (index % columns) * side;
    const y0 = Math.floor(index / columns) * side;
    const rows = [], centers = [];
    let total = 0, weightedY = 0;
    for (let y = 0; y < side; y++) {
      const xs = [];
      for (let x = 0; x < side; x++) {
        if (rgba[4 * ((y0 + y) * width + x0 + x) + 3] > 120) xs.push(x);
      }
      if (xs.length) rows.push({y, x: xs[Math.floor(xs.length / 2)], mass: xs.length});
      total += xs.length;
      weightedY += (y + .5) * xs.length;
    }
    if (!total) return {x: footX, y: footY};
    // Use the central mass, excluding thin horns, weapons and dangling legs.
    let covered = 0;
    for (const row of rows) {
      covered += row.mass;
      if (covered >= total * .22 && covered <= total * .75) centers.push(row.x);
    }
    return {x: ((centers.length ? median(centers) : rows[0].x) + .5) / side,
            y: weightedY / (total * side)};
  });
  const airborne = asset.endsWith('Drake');
  const restHeight = median(body.slice(0, columns).map((b, i) => contacts[i][1] - b.y));
  const result = [];
  for (let start = 0; start < contacts.length; start += columns) {
    const floor = contacts.slice(start, start + columns).map(p => p[1]).sort((a, b) => a - b);
    const landing = floor[Math.floor((floor.length - 1) * .85)];
    for (let i = start; i < start + columns; i++) {
      const [footX, footY] = contacts[i];
      let y = footY;
      if (airborne) y = body[i].y + restHeight;
      else if (asset === 'Gromp') y = Math.max(footY, landing);
      result.push([footX, footY, +body[i].x.toFixed(4), +y.toFixed(4)]);
    }
  }
  return result;
}
