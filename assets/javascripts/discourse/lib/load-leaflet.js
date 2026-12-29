import loadScript from "discourse/lib/load-script";

const PATH = "/plugins/discourse-npn-locations/javascripts";

// Leaflet is almost three times the size of the rest of this plugin's code, so
// it is only loaded when a map opens. Browsers keep the files for a year, so an
// update needs a new file name.
//
// True once a map can be drawn. If Leaflet can't be loaded, or doesn't come within
// PATIENCE_MS because the connection has gone silent, returns false. The next map
// that opens tries again.
export const PATIENCE_MS = 30000;

export default async function loadLeaflet() {
  let timer;
  const tooLong = new Promise((resolve, reject) => {
    timer = setTimeout(() => reject(new Error("no answer")), PATIENCE_MS);
  });
  try {
    await Promise.race([loadInOrder(), tooLong]);
    return true;
  } catch (error) {
    // eslint-disable-next-line no-console
    console.error("[npn-locations] the map didn't load", error);
    return false;
  } finally {
    clearTimeout(timer);
  }
}

async function loadInOrder() {
  await loadScript(`${PATH}/leaflet-1.9.4.js`);
  // Adds itself to Leaflet, so it has to come second.
  await loadScript(`${PATH}/leaflet.markercluster-1.5.3.js`);
}
