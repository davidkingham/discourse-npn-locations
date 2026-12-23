// The town, state and country of a place, by name only. Null when it names none.
// The server keeps the same (lib/locations/town.rb) and adds the town's point.
export function townOf(place) {
  const { city, state, country, countrycode } = place;
  const address = [city, state, country].filter(Boolean).join(", ");
  return address ? { address, city, state, country, countrycode } : null;
}
