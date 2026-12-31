import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { App } from "./App";
import "./styles.css";
import { seedDemo } from "./lib/demo";

if (import.meta.env.VITE_DEMO) seedDemo();

createRoot(document.getElementById("root")!).render(<StrictMode><App /></StrictMode>);
