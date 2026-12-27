// Everything the store listings and legal pages depend on, in one place.
// Store links point at the published App Store and Google Play listings.
export const site = {
  appName: 'NT Garage',
  company: 'Nexory',
  supportEmail: 'support@nexorytechnologies.com',
  // Shown on the legal pages as their effective date.
  policiesUpdated: '27 December 2026',
  trialDays: 14,
  // 'open' = free for every garage with no end date; 'YYYY-MM-DD' = last free
  // day; null = no offer. Must be the same as FREE_UNTIL on the server, which is
  // what enforces it. We promise 30 days' notice before an open offer ends.
  freeUntil: 'open',
  prices: { monthly: 499, yearly: 4990 },
  // Plan limits enforced by the backend (migrations/0004_billing.sql, plans.limits).
  limits: {
    trial: { billsPerMonth: 100, teamLogins: 10 },
    paid: { billsPerMonth: 2000, teamLogins: 50 },
  },
  // null = not published yet: the badge shows "Coming soon" and is not a link.
  stores: {
    appStore: 'https://apps.apple.com/in/app/nt-garage-workshop-manager/id6827033012',
    playStore: 'https://play.google.com/store/apps/details?id=com.nexory.garage',
  },
  androidPackage: 'com.nexory.garage',
}

// Free with no end date.
export const freeOpen = site.freeUntil === 'open'

// "31 March 2027" while the free period runs, else null.
export const freeUntilText =
  site.freeUntil && !freeOpen && new Date() < new Date(site.freeUntil + 'T23:59:59+05:30')
    ? new Date(site.freeUntil + 'T00:00:00+05:30').toLocaleDateString('en-IN', {
        day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Asia/Kolkata',
      })
    : null

// The offer is running, with or without an end date.
export const freeNow = freeOpen || freeUntilText !== null

export const rupees = (n) => '₹' + n.toLocaleString('en-IN')
