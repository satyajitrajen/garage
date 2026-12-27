// Everything the store listings and legal pages depend on, in one place.
// Store links point at the published App Store and Google Play listings.
export const site = {
  appName: 'NT Garage',
  company: 'Nexory',
  supportEmail: 'support@nexorytechnologies.com',
  // Shown on the legal pages as their effective date.
  policiesUpdated: '27 December 2026',
  // The free offer (server setting FREE_UNTIL=open). No end date is set; owners are promised
  // this many days' notice before plans come back.
  noticeDays: 30,
  prices: { monthly: 499, yearly: 4990 },
  // Plan limits enforced by the backend (migrations/0004_billing.sql, plans.limits).
  limits: {
    paid: { billsPerMonth: 2000, teamLogins: 50 },
  },
  // null = not published yet: the badge shows "Coming soon" and is not a link.
  stores: {
    appStore: 'https://apps.apple.com/in/app/nt-garage-workshop-manager/id6827033012',
    playStore: 'https://play.google.com/store/apps/details?id=com.nexory.garage',
  },
  androidPackage: 'com.nexory.garage',
}

export const rupees = (n) => '₹' + n.toLocaleString('en-IN')
