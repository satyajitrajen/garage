// Titles, descriptions and structured data for the prerendered pages.
// Keep prices in step with the pricing section.
export const site = {
  "url": "https://garage.nexorytechnologies.com",
  "name": "NT Garage",
  "image": "/share.png",
  // Built files to fetch early, by the start of their name: the fonts used at the top of the page.
  "preload": ["jakarta-400-800-latin-v", "sora-500-800-latin-v"]
}

const app = {
  "@context": "https://schema.org",
  "@type": "SoftwareApplication",
  "name": "NT Garage",
  "url": "https://garage.nexorytechnologies.com/",
  "applicationCategory": "BusinessApplication",
  "operatingSystem": "Android, iOS",
  "description": "Garage management app for car workshops: job cards, estimates, GST bills, payments, expenses and staff payroll. 14 days free, then ₹499 a month.",
  "offers": [
    {
      "@type": "Offer",
      "name": "Monthly",
      "price": "499",
      "priceCurrency": "INR"
    },
    {
      "@type": "Offer",
      "name": "Yearly",
      "price": "4990",
      "priceCurrency": "INR"
    }
  ],
  "publisher": {
    "@type": "Organization",
    "name": "Nexory Technologies",
    "url": "https://nexorytechnologies.com/"
  }
}

export const pages = [
  {"path": "/", "file": "index.html", "title": "NT Garage — workshop management for car garages", "description": "Garage management app for car workshops: job cards, estimates, GST bills, payments, expenses and staff payroll. 14 days free, then ₹499 a month.", jsonLd: app},
  {"path": "/privacy", "file": "privacy.html", "title": "Privacy policy — NT Garage", "description": "What NT Garage stores about your garage, staff and customers, why it is needed, and how to have it deleted."},
  {"path": "/terms", "file": "terms.html", "title": "Terms of service — NT Garage", "description": "The terms for using the NT Garage app, including accounts, the free trial and subscriptions."},
  {"path": "/refunds", "file": "refunds.html", "title": "Cancellation and refunds — NT Garage", "description": "How to cancel an NT Garage plan and when refunds apply."},
  {"path": "/support", "file": "support.html", "title": "Support — NT Garage", "description": "Get help with NT Garage: common questions, your account and data, and how to contact us."},
  {"path": "/delete-account", "file": "delete-account.html", "title": "Delete your account — NT Garage", "description": "How to delete your NT Garage account, what is deleted and what is kept."},
  {"path": "/404", "file": "404.html", "title": "Page not found — NT Garage", "noindex": true},
]
