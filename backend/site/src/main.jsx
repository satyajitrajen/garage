import { StrictMode } from 'react'
import { createRoot, hydrateRoot } from 'react-dom/client'
import { BrowserRouter } from 'react-router-dom'
import App from './App.jsx'
import './styles.css'

const app = (
  <StrictMode>
    <BrowserRouter>
      <App />
    </BrowserRouter>
  </StrictMode>
)

const root = document.getElementById('root')
const here = window.location.pathname.replace(/\/+$/, '') || '/'
// Prerendered page: attach to the existing HTML. Anything else starts from empty.
if (root.dataset.path === here && !window.location.hash) hydrateRoot(root, app)
else createRoot(root).render(app)
