"use strict";
/* Papurus Mail — landing page behaviour (no framework, no dependencies). */
const ticks = [];
let tickerRunning = false;
let lastTick = 0;
function requestTick() {
    if (tickerRunning)
        return;
    tickerRunning = true;
    requestAnimationFrame((now) => {
        tickerRunning = false;
        if (now - lastTick < 80) {
            requestTick();
            return;
        }
        lastTick = now;
        ticks.forEach((tick) => tick());
        requestTick();
    });
}
function onScroll(tick) {
    ticks.push(tick);
    tick();
    requestTick();
    // The ticker covers throttled frames; the event covers everything else.
    window.addEventListener("scroll", tick, { passive: true });
    window.addEventListener("resize", tick);
}
/* ---------- Header ---------- */
function setupHeader() {
    const header = document.querySelector("#header");
    const menu = document.querySelector("#menu");
    const nav = document.querySelector("#nav");
    if (!header)
        return;
    onScroll(() => {
        header.classList.toggle("is-scrolled", window.scrollY > 8);
    });
    if (!menu || !nav)
        return;
    const mobileNav = () => window.innerWidth <= 720;
    const setOpen = (open) => {
        nav.classList.toggle("is-open", open);
        nav.inert = mobileNav() ? !open : false;
        menu.setAttribute("aria-expanded", String(open));
    };
    nav.inert = mobileNav();
    const close = () => setOpen(false);
    menu.addEventListener("click", () => setOpen(!nav.classList.contains("is-open")));
    nav.querySelectorAll("a").forEach((link) => link.addEventListener("click", close));
    document.addEventListener("keydown", (event) => {
        if (event.key === "Escape")
            close();
    });
    window.addEventListener("resize", () => {
        if (!mobileNav())
            close();
        nav.inert = mobileNav() ? !nav.classList.contains("is-open") : false;
    });
}
/* ---------- Scroll CTA bar ---------- */
function setupCtaBar() {
    const bar = document.querySelector("#cta-bar");
    const close = document.querySelector("#cta-close");
    const hero = document.querySelector(".hero");
    const download = document.querySelector("#download");
    if (!bar || !hero || !download)
        return;
    let dismissed = false;
    let shown = false;
    bar.hidden = false;
    bar.inert = true;
    const apply = (next) => {
        if (next === shown)
            return;
        shown = next;
        bar.classList.toggle("is-visible", next);
        bar.inert = !next;
        bar.setAttribute("aria-hidden", String(!next));
    };
    const update = () => {
        if (dismissed)
            return apply(false);
        const heroEnd = hero.offsetTop + hero.offsetHeight * 0.55;
        const downloadTop = download.offsetTop - window.innerHeight * 0.8;
        apply(window.scrollY > heroEnd && window.scrollY < downloadTop);
    };
    onScroll(update);
    close?.addEventListener("click", () => {
        dismissed = true;
        apply(false);
    });
}
/* ---------- Sticky story ---------- */
const STORY_CAPTIONS = [
    "One mailbox added, nothing fetched yet.",
    "Compose opens as a sheet over the inbox, not a second window.",
    "Settings → Appearance: shape, palette, brightness and glass strength.",
];
function setupStory() {
    const stage = document.querySelector("#story-window");
    const steps = Array.from(document.querySelectorAll(".story__step"));
    const images = Array.from(document.querySelectorAll(".story__img"));
    const pips = Array.from(document.querySelectorAll(".story__progress i"));
    const caption = document.querySelector("#story-caption");
    if (!stage || steps.length === 0 || images.length === 0)
        return;
    let active = -1;
    const resize = () => {
        const image = images[Math.max(0, active)];
        if (!image)
            return;
        const width = stage.clientWidth;
        const natural = Number(image.getAttribute("width"));
        const naturalHeight = Number(image.getAttribute("height"));
        if (width === 0 || !natural || !naturalHeight)
            return;
        const header = document.querySelector("#header");
        const ceiling = window.innerHeight - (header?.offsetHeight ?? 64) - 52;
        const height = Math.min(width * (naturalHeight / natural), Math.max(240, ceiling));
        stage.style.height = `${Math.round(height)}px`;
    };
    const setActive = (index) => {
        if (index === active || index < 0 || index >= steps.length)
            return;
        active = index;
        steps.forEach((step, i) => step.classList.toggle("is-active", i === index));
        images.forEach((image, i) => image.classList.toggle("is-active", i === index));
        pips.forEach((pip, i) => pip.classList.toggle("is-on", i === index));
        if (caption)
            caption.textContent = STORY_CAPTIONS[index] ?? "";
        resize();
    };
    window.addEventListener("resize", resize);
    setActive(0);
    resize();
    // Geometry beats observers here: whichever step is nearest the middle of
    // the viewport owns the window. Works with smooth scrolling and drags alike.
    const pick = () => {
        const middle = window.innerHeight / 2;
        let best = 0;
        let distance = Number.POSITIVE_INFINITY;
        steps.forEach((step, index) => {
            const rect = step.getBoundingClientRect();
            const centre = rect.top + rect.height / 2;
            const delta = Math.abs(centre - middle);
            if (delta < distance) {
                distance = delta;
                best = index;
            }
        });
        setActive(best);
    };
    onScroll(pick);
}
/* ---------- Lightbox ---------- */
function setupLightbox() {
    const dialog = document.querySelector("#lightbox");
    const image = document.querySelector("#lightbox-img");
    const counter = document.querySelector("#lightbox-count");
    const prev = document.querySelector("#lightbox-prev");
    const next = document.querySelector("#lightbox-next");
    const close = document.querySelector("#lightbox-close");
    if (!dialog || !image || !counter || !prev || !next || !close)
        return;
    const links = Array.from(document.querySelectorAll("[data-shot]"));
    if (links.length === 0)
        return;
    const multiple = links.length > 1;
    prev.hidden = !multiple;
    next.hidden = !multiple;
    counter.hidden = !multiple;
    let index = 0;
    const updateScrollHint = () => {
        dialog.classList.toggle("has-scrollbar", image.scrollHeight > dialog.clientHeight);
    };
    image.addEventListener("load", updateScrollHint);
    dialog.addEventListener("scroll", updateScrollHint);
    const render = () => {
        const link = links[index];
        const img = link.querySelector("img");
        image.src = link.getAttribute("href") ?? "";
        image.alt = img?.alt ?? "";
        counter.textContent = `${index + 1} / ${links.length}`;
        updateScrollHint();
    };
    links.forEach((link, i) => {
        link.addEventListener("click", (event) => {
            event.preventDefault();
            index = i;
            render();
            dialog.showModal();
            requestAnimationFrame(updateScrollHint);
        });
    });
    const step = (delta) => {
        index = (index + delta + links.length) % links.length;
        render();
    };
    prev.addEventListener("click", () => step(-1));
    next.addEventListener("click", () => step(1));
    close.addEventListener("click", () => dialog.close());
    dialog.addEventListener("click", (event) => {
        if (event.target === dialog)
            dialog.close();
    });
    dialog.addEventListener("keydown", (event) => {
        if (!multiple)
            return;
        if (event.key === "ArrowLeft") {
            event.preventDefault();
            step(-1);
        }
        if (event.key === "ArrowRight") {
            event.preventDefault();
            step(1);
        }
    });
}
function init() {
    setupHeader();
    setupCtaBar();
    setupStory();
    setupLightbox();
}
if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init, { once: true });
}
else {
    init();
}
