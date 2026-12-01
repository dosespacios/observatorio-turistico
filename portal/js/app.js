/* Observatorio Turístico Internacional · portal
 * Lee window.OBSERVATORIO (índice: países, regiones y datos de nivel país/región) generado por
 * Export-PortalData.ps1 y, al elegir una región, carga su fichero de detalle (data/regiones/<id>.js).
 * Jerarquía: País > Región (comunidad autónoma / estado) > Provincia (si el país la tiene) > Destino.
 * Estado de los filtros en la URL (#pais=es&region=...&prov=...) para poder compartir enlaces.
 */
(function () {
  'use strict';

  const D = window.OBSERVATORIO;
  if (!D) {
    document.querySelector('main').innerHTML =
      '<p class="empty">No se encuentran los datos. Ejecuta Update-Observatorio.ps1 para generar portal/data/observatorio.js.</p>';
    return;
  }

  // ------------------------------------------------------------ constantes y formato
  const MESES = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
  const MES_NUMS = MESES.map((_, i) => i + 1);
  const TIPOS = ['Hotel', 'Apartamento turístico', 'Camping', 'Turismo rural', 'Albergue'];
  const TIPO_PLURAL = { 'Hotel': 'Hoteles', 'Apartamento turístico': 'Apartamentos turísticos', 'Camping': 'Campings', 'Turismo rural': 'Turismo rural', 'Albergue': 'Albergues' };
  const TODOS = 'todos';
  const MAX_AEROPUERTOS = 6;
  const COLORS = { a: '#1f7bc4', b: '#f26b1d', c: '#7fb3e0', grid: '#e6ebf1', text: '#5b6b7d', resto: '#b8c4d1' };
  const PALETTE = ['#1f7bc4', '#f26b1d', '#12805c', '#8e44ad', '#d4a017', '#c0392b'];

  const nf0 = new Intl.NumberFormat('es-ES', { maximumFractionDigits: 0 });
  const nf1 = new Intl.NumberFormat('es-ES', { minimumFractionDigits: 1, maximumFractionDigits: 1 });
  const nf2 = new Intl.NumberFormat('es-ES', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const fmtInt = v => (v == null ? '—' : nf0.format(v));
  const fmtPct = v => (v == null ? '—' : nf1.format(v) + ' %');
  const fmtDias = v => (v == null ? '—' : nf2.format(v));
  const fmtCompact = v => {
    if (v == null) return '—';
    if (Math.abs(v) >= 1e6) return nf2.format(v / 1e6) + ' M';
    if (Math.abs(v) >= 1e4) return nf1.format(v / 1e3) + ' mil';
    return nf0.format(v);
  };
  const esc = s => String(s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const porNombre = (a, b) => a.nombre.localeCompare(b.nombre, 'es');

  const terr = D.territorios;
  const byId = Object.fromEntries(terr.map(t => [t.id, t]));
  const PAISES = D.paises || { es: { nombre: 'España', etiquetaRegion: 'Comunidad', etiquetaProvincia: 'Provincia', totalNacional: true } };

  // ------------------------------------------------------------ estado
  const state = { pais: Object.keys(PAISES)[0], region: '', prov: '', dest: '', anio: null, tipo: 'Hotel', evol: 'viajeros' };
  const pais = () => PAISES[state.pais] || {};
  const paisNombre = () => pais().nombre;
  const delPais = t => t.pais === paisNombre();
  /** Países sin nivel regional (República Dominicana): País > Destino. */
  const sinRegion = () => !pais().etiquetaRegion;

  function readHash() {
    const p = new URLSearchParams(location.hash.slice(1));
    state.pais = PAISES[p.get('pais')] ? p.get('pais') : Object.keys(PAISES)[0];
    state.region = p.get('region') || p.get('ccaa') || '';   // 'ccaa': enlaces de la versión anterior
    state.prov = p.get('prov') || '';
    state.dest = p.get('dest') || '';
    if (p.get('tipo')) state.tipo = p.get('tipo');
    if (p.get('evol')) state.evol = p.get('evol');
    if (p.get('anio')) state.anio = +p.get('anio');
  }
  function writeHash() {
    const p = new URLSearchParams();
    for (const k of ['pais', 'region', 'prov', 'dest', 'anio', 'tipo', 'evol']) if (state[k] !== '' && state[k] != null) p.set(k, state[k]);
    history.replaceState(null, '', '#' + p.toString());
  }

  // ------------------------------------------------------------ territorios del país
  const regionId = nombre => (terr.find(t => t.nivel === 'Región' && delPais(t) && t.nombre === nombre) || {}).id;
  const provId = nombre => (terr.find(t => t.nivel === 'Provincia' && delPais(t) && t.nombre === nombre) || {}).id;
  const regionDeProv = nombre => (terr.find(t => t.nivel === 'Provincia' && delPais(t) && t.nombre === nombre) || {}).region;
  const regiones = () => terr.filter(t => t.nivel === 'Región' && delPais(t)).sort(porNombre).map(t => t.nombre);
  const provinciasDe = region => terr.filter(t => t.nivel === 'Provincia' && delPais(t) && (!region || t.region === region)).sort(porNombre).map(t => t.nombre);
  function destinosDe(region, prov) {
    if (!region && !sinRegion()) return { zonas: [], puntos: [] };
    // Las zonas sin provincia asignada se muestran en toda su región.
    const dentro = t => delPais(t) && (sinRegion() || t.region === region) && (!prov || !(t.provincias || []).length || t.provincias.includes(prov));
    const conDatos = t => !!D.aloj[t.id];
    return {
      zonas: terr.filter(t => t.nivel === 'Zona turística' && dentro(t) && conDatos(t)).sort(porNombre),
      puntos: terr.filter(t => t.nivel === 'Punto turístico' && dentro(t) && conDatos(t)).sort(porNombre),
    };
  }
  function territorioActual() {
    if (state.dest) return state.dest;
    if (state.prov) return provId(state.prov);
    if (state.region) return regionId(state.region);
    return state.pais;
  }
  const pluralRegion = () => (pais().etiquetaRegion === 'Comunidad' ? 'Comunidades autónomas' : (pais().etiquetaRegion || 'Región') + 's');

  // ------------------------------------------------------------ carga diferida por región
  const cargadas = {};
  window.OBSERVATORIO_CARGA = (id, p) => {
    Object.assign(D.aloj, p.aloj || {});
    Object.assign(D.conect, p.conect || {});
    Object.assign(D.frontur, p.frontur || {});
    cargadas[id] = true;
  };
  function cargarRegion(id) {
    if (!id || cargadas[id] || !D.ficheros || !D.ficheros[id]) return Promise.resolve();
    return new Promise((resolve, reject) => {
      const s = document.createElement('script');
      s.src = D.ficheros[id] + '?v=' + encodeURIComponent(D.generado || '');
      s.onload = () => resolve();
      s.onerror = () => reject(new Error('No se pudo cargar ' + D.ficheros[id]));
      document.head.appendChild(s);
    });
  }

  // ------------------------------------------------------------ acceso a datos
  const ymKey = (y, m) => `${y}-${String(m).padStart(2, '0')}`;

  /** Serie mensual {AAAA-MM: valor} de un indicador. Con tipo 'todos' suma los tipos (sólo indicadores sumables). */
  function serie(tid, tipo, res, ind) {
    const t = D.aloj[tid];
    if (!t) return null;
    if (tipo !== TODOS) return (t[tipo] && t[tipo][res] && t[tipo][res][ind]) || null;
    const info = D.indicadores[ind];
    if (info && info.agregacion !== 'suma') return null;
    const out = {};
    let any = false;
    for (const tp of TIPOS) {
      const s = t[tp] && t[tp][res] && t[tp][res][ind];
      if (!s) continue;
      for (const [k, v] of Object.entries(s)) { out[k] = (out[k] || 0) + v; any = true; }
    }
    return any ? out : null;
  }
  const tieneSerie = (tid, tipo, ind) => !!serie(tid, tipo, 'Total', ind);

  /** Indicador de ocupación y de oferta disponible para ese territorio (España publica plazas; México, cuartos). */
  function ocupInd(tid, tipo) {
    if (tipo === 'Camping') return { id: 'ocupacion_parcelas', label: 'Ocupación por parcelas' };
    if (tipo !== TODOS && !tieneSerie(tid, tipo, 'ocupacion_plazas') && tieneSerie(tid, tipo, 'ocupacion_habitaciones'))
      return { id: 'ocupacion_habitaciones', label: 'Ocupación por habitaciones' };
    return { id: 'ocupacion_plazas', label: 'Ocupación por plazas' };
  }
  function ofertaInd(tid, tipo) {
    if (tipo === 'Camping') return { id: 'parcelas', label: 'Parcelas (media mensual)' };
    if (!tieneSerie(tid, tipo, 'plazas') && tieneSerie(tid, tipo, 'habitaciones')) return { id: 'habitaciones', label: 'Habitaciones (media mensual)' };
    return { id: 'plazas', label: 'Plazas ofertadas (media mensual)' };
  }

  const mesesCon = (s, y) => (s ? MES_NUMS.filter(m => s[ymKey(y, m)] != null) : []);
  /** Suma de la serie en esos meses; null si falta alguno. */
  function sumMeses(s, y, meses) {
    if (!s || !meses.length) return null;
    let tot = 0;
    for (const m of meses) { const v = s[ymKey(y, m)]; if (v == null) return null; tot += v; }
    return tot;
  }
  /** Suma de lo disponible en esos meses; null si no hay ninguno. */
  function sumDisp(s, y, meses) {
    let t = null;
    for (const m of meses) { const v = s && s[ymKey(y, m)]; if (v != null) t = (t || 0) + v; }
    return t;
  }
  function avgMeses(s, y, meses) { const t = sumMeses(s, y, meses); return t == null ? null : t / meses.length; }
  const pctVar = (a, b) => (a == null || b == null || b === 0 ? null : ((a - b) / b) * 100);
  /** Total de varias series y variación interanual sólo con las series presentes en ambos años. */
  function totalHomogeneo(series, y, meses) {
    let total = null, act = 0, prev = 0, comparable = false;
    for (const s of series) {
      const v = sumDisp(s, y, meses), vp = sumDisp(s, y - 1, meses);
      if (v != null) total = (total || 0) + v;
      if (v != null && vp != null) { act += v; prev += vp; comparable = true; }
    }
    return { total, delta: comparable ? pctVar(act, prev) : null };
  }
  const mesesUnion = (series, y) => [...new Set(series.flatMap(s => mesesCon(s, y)))].sort((a, b) => a - b);

  function periodoTxt(meses) {
    if (!meses.length) return 'sin datos';
    if (meses.length === 12) return 'año completo';
    if (meses.length === 1) return MESES[meses[0] - 1];
    const consecutivos = meses.every((m, i) => i === 0 || m === meses[i - 1] + 1);
    return consecutivos ? `${MESES[meses[0] - 1]}–${MESES[meses[meses.length - 1] - 1]}` : `${meses.length} meses`;
  }

  /** Años con datos de viajeros en el territorio (o, si no tiene, en su país). */
  function aniosDisponibles(tid) {
    const anios = new Set();
    const desde = id => {
      const t = D.aloj[id]; if (!t) return;
      for (const tp of Object.values(t)) for (const s of Object.values(tp.Total || {})) Object.keys(s).forEach(k => anios.add(+k.slice(0, 4)));
    };
    desde(tid);
    if (!anios.size) terr.filter(delPais).forEach(t => desde(t.id));
    return [...anios].sort();
  }

  /** Indicadores clave de un territorio para un año (comparando los mismos meses del año anterior). */
  function resumen(tid, tipo, y) {
    const viaj = serie(tid, tipo, 'Total', 'viajeros');
    const pern = serie(tid, tipo, 'Total', 'pernoctaciones');
    const meses = mesesCon(viaj, y);
    const r = { meses };
    r.viajeros = sumMeses(viaj, y, meses);
    r.viajerosPrev = sumMeses(viaj, y - 1, meses);
    r.pern = sumMeses(pern, y, meses);
    r.pernPrev = sumMeses(pern, y - 1, meses);
    r.estancia = r.pern != null && r.viajeros ? r.pern / r.viajeros : null;
    r.estanciaPrev = r.pernPrev != null && r.viajerosPrev ? r.pernPrev / r.viajerosPrev : null;

    const occ = serie(tid, tipo, 'Total', ocupInd(tid, tipo).id);
    // Destinos que sólo publican ocupación (República Dominicana): el periodo lo marca la ocupación.
    if (!meses.length) mesesCon(occ, y).forEach(m => meses.push(m));
    const occMeses = mesesCon(occ, y).filter(m => meses.includes(m));
    r.ocup = avgMeses(occ, y, occMeses);
    r.ocupPrev = avgMeses(occ, y - 1, occMeses);

    const of = serie(tid, tipo, 'Total', ofertaInd(tid, tipo).id);
    const ofMeses = mesesCon(of, y);
    r.oferta = avgMeses(of, y, ofMeses);
    r.ofertaPrev = avgMeses(of, y - 1, ofMeses);

    const ext = serie(tid, tipo, 'No residentes', 'viajeros');
    const ve = sumMeses(ext, y, meses), vePrev = sumMeses(ext, y - 1, meses);
    r.ext = ve != null && r.viajeros ? (ve / r.viajeros) * 100 : null;
    r.extPrev = vePrev != null && r.viajerosPrev ? (vePrev / r.viajerosPrev) * 100 : null;
    return r;
  }
  const tiposDe = tid => {
    const t = D.aloj[tid] || {};
    return TIPOS.filter(tp => t[tp] && t[tp].Total && Object.keys(t[tp].Total).length);
  };
  const conDato = r => r.viajeros != null || r.ocup != null;

  // ------------------------------------------------------------ filtros
  const $ = id => document.getElementById(id);
  const fPais = $('f-pais'), fRegion = $('f-region'), fProv = $('f-prov'), fDest = $('f-dest'), fAnio = $('f-anio'), fTipo = $('f-tipo');

  function opt(value, label, selected) {
    const o = document.createElement('option');
    o.value = value; o.textContent = label; if (selected) o.selected = true;
    return o;
  }

  /** Corrige combinaciones imposibles. Debe llamarse con la región ya cargada. */
  function normalizarEstado() {
    if (!PAISES[state.pais]) state.pais = Object.keys(PAISES)[0];
    if (state.prov && !state.region) state.region = regionDeProv(state.prov) || '';
    if (state.region && !regiones().includes(state.region)) state.region = '';
    if (!pais().etiquetaProvincia) state.prov = '';
    if (state.prov && !provinciasDe(state.region).includes(state.prov)) state.prov = '';
    const d = destinosDe(state.region, state.prov);
    if (state.dest && ![...d.zonas, ...d.puntos].some(t => t.id === state.dest)) state.dest = '';
    // Si el nivel elegido no tiene datos propios (p. ej. un estado de México, del que sólo hay destinos),
    // se muestra su primer destino.
    if (state.region && !state.dest && !D.aloj[territorioActual()]) {
      const primero = [...d.puntos, ...d.zonas][0];
      if (primero) state.dest = primero.id;
    }
    const anios = aniosDisponibles(territorioActual());
    if (!anios.includes(state.anio)) state.anio = anios[anios.length - 1];
    const tipos = tiposDe(territorioActual());
    if (state.tipo !== TODOS && !tipos.includes(state.tipo)) state.tipo = tipos[0] || 'Hotel';
    if (state.tipo === TODOS && tipos.length < 2) state.tipo = tipos[0] || 'Hotel';
  }

  function pintarFiltros() {
    fPais.replaceChildren(...Object.entries(PAISES).map(([id, p]) => opt(id, p.nombre, id === state.pais)));

    fRegion.parentElement.style.display = sinRegion() ? 'none' : '';
    $('lbl-region').textContent = pais().etiquetaRegion || 'Región';
    const regOpts = regiones().map(r => opt(r, r, r === state.region));
    if (pais().totalNacional) regOpts.unshift(opt('', `${paisNombre()} (total nacional)`, !state.region));
    else regOpts.unshift(opt('', `Elige ${(pais().etiquetaRegion || 'región').toLowerCase()}…`, !state.region));
    fRegion.replaceChildren(...regOpts);

    // Provincia: sólo en los países que la tienen. Sin región elegida ofrece todas, agrupadas por región.
    const conProv = !!pais().etiquetaProvincia;
    $('filtro-prov').style.display = conProv ? '' : 'none';
    if (conProv) {
      $('lbl-prov').textContent = pais().etiquetaProvincia;
      const items = [opt('', state.region ? 'Todas las provincias' : 'Elige provincia…', !state.prov)];
      if (state.region) provinciasDe(state.region).forEach(p => items.push(opt(p, p, p === state.prov)));
      else for (const r of regiones()) {
        const g = document.createElement('optgroup'); g.label = r;
        provinciasDe(r).forEach(p => g.appendChild(opt(p, p, p === state.prov)));
        if (g.children.length) items.push(g);
      }
      fProv.replaceChildren(...items);
    }

    const d = destinosDe(state.region, state.prov);
    const tieneDatosPropios = !!D.aloj[state.prov ? provId(state.prov) : regionId(state.region)];
    const items = [];
    if (sinRegion()) items.push(opt('', `${paisNombre()} (total nacional)`, !state.dest));
    else if (!state.region) items.push(opt('', `Elige ${(pais().etiquetaRegion || 'región').toLowerCase()}…`, true));
    else if (tieneDatosPropios) items.push(opt('', state.prov ? `Toda la provincia de ${state.prov}` : `Toda la ${(pais().etiquetaRegion || 'región').toLowerCase()}`, !state.dest));
    for (const [label, list] of [['Zonas turísticas', d.zonas], ['Destinos', d.puntos]]) {
      if (!list.length) continue;
      const g = document.createElement('optgroup'); g.label = label;
      list.forEach(t => g.appendChild(opt(t.id, t.nombre, t.id === state.dest)));
      items.push(g);
    }
    fDest.replaceChildren(...items);
    fDest.disabled = !d.zonas.length && !d.puntos.length;

    const anios = aniosDisponibles(territorioActual());
    fAnio.replaceChildren(...anios.slice().reverse().map(a => opt(a, a, a === state.anio)));

    const tipos = tiposDe(territorioActual());
    const tOpts = tipos.map(t => opt(t, TIPO_PLURAL[t], t === state.tipo));
    if (tipos.length > 1) tOpts.push(opt(TODOS, 'Todos los alojamientos', state.tipo === TODOS));
    if (!tOpts.length) tOpts.push(opt('Hotel', 'Sin datos', true));
    fTipo.replaceChildren(...tOpts);
    fTipo.disabled = tipos.length < 2;
  }

  fPais.addEventListener('change', () => { state.pais = fPais.value; state.region = ''; state.prov = ''; state.dest = ''; render(); });
  fRegion.addEventListener('change', () => { state.region = fRegion.value; state.prov = ''; state.dest = ''; render(); });
  fProv.addEventListener('change', () => {
    state.prov = fProv.value; state.dest = '';
    if (state.prov && !state.region) state.region = regionDeProv(state.prov) || '';
    render();
  });
  fDest.addEventListener('change', () => {
    state.dest = fDest.value;
    // Un destino de una sola provincia fija también la provincia (las zonas que cruzan provincias la dejan libre).
    const t = byId[state.dest];
    if (t && !state.prov && pais().etiquetaProvincia && t.provincias && t.provincias.length === 1) state.prov = t.provincias[0];
    render();
  });
  fAnio.addEventListener('change', () => { state.anio = +fAnio.value; render(); });
  fTipo.addEventListener('change', () => { state.tipo = fTipo.value; render(); });
  window.addEventListener('hashchange', () => { readHash(); render(false); });

  // ------------------------------------------------------------ componentes
  function kpi(label, value, delta, deltaTxt) {
    let cls = 'na', txt = 'sin comparativa';
    if (delta != null && isFinite(delta)) {
      cls = delta > 0.05 ? 'up' : delta < -0.05 ? 'down' : 'na';
      txt = (delta > 0 ? '▲ ' : delta < 0 ? '▼ ' : '') + deltaTxt(delta) + ` vs ${state.anio - 1}`;
    }
    return `<div class="kpi"><div class="kpi-label">${esc(label)}</div><div class="kpi-value">${value}</div><div class="kpi-delta ${cls}">${txt}</div></div>`;
  }
  const dPct = d => nf1.format(Math.abs(d)) + ' %';
  const dPp = d => nf1.format(Math.abs(d)) + ' p.p.';
  const dDias = d => nf2.format(Math.abs(d)) + ' días';

  const charts = {};
  function chart(id, config) {
    const canvas = $(id);
    const box = canvas.parentElement;
    box.querySelector('.empty') && box.querySelector('.empty').remove();
    canvas.style.display = '';
    if (charts[id]) { charts[id].destroy(); delete charts[id]; }
    if (!window.Chart) { vacio(id, 'No se ha podido cargar la librería de gráficos (requiere conexión a internet).'); return; }
    charts[id] = new Chart(canvas, config);
  }
  /** Muestra u oculta la tarjeta de un gráfico; si en su fila queda sola, ocupa todo el ancho. */
  function mostrarTarjeta(id, visible) {
    const card = $(id).closest('.card');
    card.style.display = visible ? '' : 'none';
    const grid = card.closest('.grid-2');
    if (grid) grid.classList.toggle('grid-1', [...grid.children].filter(c => c.style.display !== 'none').length < 2);
  }
  function vacio(id, msg) {
    if (charts[id]) { charts[id].destroy(); delete charts[id]; }
    const canvas = $(id), box = canvas.parentElement;
    canvas.style.display = 'none';
    let e = box.querySelector('.empty');
    if (!e) { e = document.createElement('div'); e.className = 'empty'; box.appendChild(e); }
    e.textContent = msg;
  }

  if (window.Chart) {
    Chart.defaults.font.family = getComputedStyle(document.body).fontFamily;
    Chart.defaults.color = COLORS.text;
    Chart.defaults.maintainAspectRatio = false;
    Chart.defaults.plugins.legend.display = false;
  }
  const ejes = (yFmt, stacked) => ({
    x: { grid: { display: false }, stacked: !!stacked },
    y: { beginAtZero: true, stacked: !!stacked, grid: { color: COLORS.grid }, ticks: { callback: v => yFmt(v) } },
  });
  const ejesH = () => ({
    x: { beginAtZero: true, grid: { color: COLORS.grid }, ticks: { callback: v => fmtCompact(v) } },
    y: { grid: { display: false } },
  });

  // ------------------------------------------------------------ secciones
  function pintarCabecera(tid) {
    const t = byId[tid];
    const nombre = t ? t.nombre : paisNombre();
    const tipoTxt = state.tipo === TODOS ? 'Alojamientos turísticos' : TIPO_PLURAL[state.tipo];
    $('titulo').textContent = `${nombre} · ${state.anio || '—'}`;
    const r = resumen(tid, state.tipo, state.anio);
    const nivel = t && (t.nivel === 'Zona turística' || t.nivel === 'Punto turístico') ? (t.nivel === 'Punto turístico' ? 'Destino' : t.nivel) : '';
    const ruta = [paisNombre(), state.region, state.prov, nivel].filter(Boolean).join(' › ');
    $('subtitulo').textContent = `${tipoTxt} · ${ruta} · periodo: ${periodoTxt(r.meses)}` +
      (r.meses.length && r.meses.length < 12 ? ` (comparado con los mismos meses de ${state.anio - 1})` : '');
    $('brand-sub').textContent = `Sistema de inteligencia turística · ${Object.values(PAISES).map(p => p.nombre).join(' · ')}`;
    $('tag-aloj').textContent = pais().fuentes ? pais().fuentes.split(',')[0] + ' · Ocupación en alojamientos' : 'Ocupación en alojamientos';
  }

  function pintarAlojamiento(tid) {
    const y = state.anio, tipo = state.tipo;
    const r = resumen(tid, tipo, y);
    const oc = ocupInd(tid, tipo), of = ofertaInd(tid, tipo);
    // Se omiten los indicadores que el destino no publica (p. ej. República Dominicana sólo da ocupación).
    const tarjetas = [
      [r.viajeros, () => kpi('Viajeros', fmtCompact(r.viajeros), pctVar(r.viajeros, r.viajerosPrev), dPct)],
      [r.pern, () => kpi('Pernoctaciones', fmtCompact(r.pern), pctVar(r.pern, r.pernPrev), dPct)],
      [r.estancia, () => kpi('Estancia media (días)', fmtDias(r.estancia), r.estancia != null && r.estanciaPrev != null ? r.estancia - r.estanciaPrev : null, dDias)],
      [tipo === TODOS ? 0 : r.ocup, () => kpi(tipo === TODOS ? 'Ocupación (elige un tipo de alojamiento)' : oc.label, tipo === TODOS ? '—' : fmtPct(r.ocup), r.ocup != null && r.ocupPrev != null ? r.ocup - r.ocupPrev : null, dPp)],
      [r.oferta, () => kpi(of.label, fmtInt(r.oferta), pctVar(r.oferta, r.ofertaPrev), dPct)],
      [r.ext, () => kpi('Viajeros no residentes', fmtPct(r.ext), r.ext != null && r.extPrev != null ? r.ext - r.extPrev : null, dPp)],
    ];
    const visibles = tarjetas.filter(([v]) => v != null);
    $('kpis-aloj').innerHTML = (visibles.length ? visibles : tarjetas).map(([, f]) => f()).join('');

    // Evolución mensual
    // Sólo las pestañas con datos (p. ej. República Dominicana sólo publica ocupación).
    const hayViaj = tieneSerie(tid, tipo, 'viajeros'), hayPern = tieneSerie(tid, tipo, 'pernoctaciones');
    const hayOcup = tipo !== TODOS && tieneSerie(tid, tipo, oc.id);
    const opciones = [['viajeros', 'Viajeros', hayViaj], ['pernoctaciones', 'Pernoctaciones', hayPern], ['ocupacion', 'Ocupación', hayOcup], ['estancia', 'Estancia media', hayViaj && hayPern]]
      .filter(o => o[2]);
    if (!opciones.length) opciones.push(['viajeros', 'Viajeros', false]);
    if (!opciones.some(([k]) => k === state.evol)) state.evol = opciones[0][0];
    $('tabs-evol').innerHTML = opciones.map(([k, l]) =>
      `<button type="button" role="tab" data-k="${k}" aria-selected="${k === state.evol}">${l}</button>`).join('');
    $('tabs-evol').querySelectorAll('button').forEach(b => b.addEventListener('click', () => { state.evol = b.dataset.k; writeHash(); pintarAlojamiento(tid); }));

    const mensual = yy => {
      const viaj = serie(tid, tipo, 'Total', 'viajeros'), pern = serie(tid, tipo, 'Total', 'pernoctaciones');
      const occ = serie(tid, tipo, 'Total', oc.id);
      return MES_NUMS.map(m => {
        const k = ymKey(yy, m);
        switch (state.evol) {
          case 'viajeros': return viaj ? viaj[k] ?? null : null;
          case 'pernoctaciones': return pern ? pern[k] ?? null : null;
          case 'ocupacion': return occ ? occ[k] ?? null : null;
          case 'estancia': return viaj && pern && viaj[k] ? pern[k] / viaj[k] : null;
        }
        return null;
      });
    };
    const act = mensual(y), ant = mensual(y - 1);
    $('lg-actual').textContent = y; $('lg-anterior').textContent = y - 1;
    const yFmt = state.evol === 'ocupacion' ? (v => nf0.format(v) + ' %') : state.evol === 'estancia' ? (v => nf1.format(v)) : fmtCompact;
    if (act.every(v => v == null) && ant.every(v => v == null)) vacio('ch-evol', 'Sin datos publicados para esta combinación.');
    else chart('ch-evol', {
      type: 'line',
      data: {
        labels: MESES, datasets: [
          { label: String(y), data: act, borderColor: COLORS.a, backgroundColor: COLORS.a, borderWidth: 2.5, tension: .3, pointRadius: 3 },
          { label: String(y - 1), data: ant, borderColor: COLORS.b, backgroundColor: COLORS.b, borderWidth: 2, borderDash: [5, 4], tension: .3, pointRadius: 2 },
        ],
      },
      options: {
        interaction: { mode: 'index', intersect: false }, scales: ejes(yFmt),
        plugins: { tooltip: { callbacks: { label: c => `${c.dataset.label}: ${c.raw == null ? '—' : state.evol === 'ocupacion' ? fmtPct(c.raw) : state.evol === 'estancia' ? fmtDias(c.raw) + ' días' : fmtInt(c.raw)}` } } },
      },
    });

    // Origen
    $('lg-residentes').textContent = `Residentes en ${paisNombre()}`;
    const es = serie(tid, tipo, 'Residentes', 'viajeros'), ex = serie(tid, tipo, 'No residentes', 'viajeros');
    // Países que no publican la residencia (República Dominicana): se oculta la tarjeta.
    mostrarTarjeta('ch-origen', terr.some(x => delPais(x) && D.aloj[x.id] && Object.values(D.aloj[x.id]).some(tp => tp['No residentes'])));
    const dEs = MES_NUMS.map(m => (es ? es[ymKey(y, m)] ?? null : null));
    const dEx = MES_NUMS.map(m => (ex ? ex[ymKey(y, m)] ?? null : null));
    if (dEs.every(v => v == null) && dEx.every(v => v == null)) vacio('ch-origen', 'Sin datos de residencia para esta combinación.');
    else chart('ch-origen', {
      type: 'bar',
      data: {
        labels: MESES, datasets: [
          { label: `Residentes en ${paisNombre()}`, data: dEs, backgroundColor: COLORS.a, borderRadius: 3 },
          { label: 'No residentes', data: dEx, backgroundColor: COLORS.c, borderRadius: 3 },
        ],
      },
      options: {
        interaction: { mode: 'index', intersect: false }, scales: ejes(fmtCompact, true),
        plugins: { tooltip: { callbacks: { label: c => `${c.dataset.label}: ${fmtInt(c.raw)}` } } },
      },
    });

    pintarTabla(tid);
  }

  function pintarTabla(tid) {
    const y = state.anio, tipo = state.tipo;
    const t = byId[tid];
    let grupos;
    if (!pais().totalNacional) {
      // Países con destinos sueltos (México): comparativa de todos sus destinos.
      grupos = [['Destinos', terr.filter(x => delPais(x) && (x.nivel === 'Punto turístico' || x.nivel === 'Zona turística')).sort(porNombre).map(x => x.id)]];
      $('tabla-titulo').textContent = `Comparativa de destinos · ${paisNombre()}`;
    } else if (sinRegion()) {
      // Países sin regiones (República Dominicana): total nacional y todos sus destinos.
      const d = destinosDe('', '');
      grupos = [[paisNombre(), [state.pais]], ['Zonas turísticas', d.zonas.map(z => z.id)], ['Destinos', d.puntos.map(p => p.id)]];
      $('tabla-titulo').textContent = `Comparativa de destinos · ${paisNombre()}`;
    } else if (!state.region) {
      grupos = [
        [paisNombre(), [state.pais]],
        [pluralRegion(), terr.filter(x => x.nivel === 'Región' && delPais(x)).map(x => x.id)],
      ];
      $('tabla-titulo').textContent = `Comparativa por ${(pais().etiquetaRegion || 'región').toLowerCase()} · ${paisNombre()}`;
    } else if (!state.prov && !state.dest) {
      const d = destinosDe(state.region, '');
      grupos = [
        [pais().etiquetaRegion || 'Región', [regionId(state.region)]],
        ['Provincias', provinciasDe(state.region).map(provId)],
        ['Zonas turísticas', d.zonas.map(z => z.id)],
        ['Destinos', d.puntos.map(p => p.id)],
      ];
      $('tabla-titulo').textContent = `Comparativa por territorio · ${state.region}`;
    } else {
      const prov = state.prov || (t && t.provincias && t.provincias[0]);
      const d = destinosDe(state.region, prov);
      grupos = [
        ['Provincia', [provId(prov)]],
        ['Zonas turísticas', d.zonas.map(z => z.id)],
        ['Destinos', d.puntos.map(p => p.id)],
      ];
      $('tabla-titulo').textContent = prov ? `Comparativa de destinos · provincia de ${prov}` : `Comparativa de destinos · ${state.region}`;
    }

    const delta = v => (v == null ? '<td>—</td>' : `<td class="${v > 0 ? 'up' : v < 0 ? 'down' : ''}">${v > 0 ? '+' : ''}${nf1.format(v)} %</td>`);
    let html = `<thead><tr><th>Territorio</th><th>Viajeros</th><th>Var.</th><th>Pernoctaciones</th><th>Var.</th>
      <th>Estancia media</th><th>Ocupación</th><th>No residentes</th></tr></thead><tbody>`;
    let filas = 0;
    for (const [label, ids] of grupos) {
      const rows = ids.filter(Boolean).map(id => [id, resumen(id, tipo, y)]).filter(([, r]) => conDato(r));
      if (!rows.length) continue;
      html += `<tr class="group"><td colspan="8">${esc(label)}</td></tr>`;
      rows.sort((a, b) => (b[1].viajeros || 0) - (a[1].viajeros || 0) || (b[1].ocup || 0) - (a[1].ocup || 0));
      for (const [id, r] of rows) {
        const tt = byId[id];
        const nombre = id !== tid && tt.nivel !== 'País' ? `<button class="link" data-id="${esc(id)}">${esc(tt.nombre)}</button>` : esc(tt.nombre);
        html += `<tr class="${id === tid ? 'sel' : ''}"><td>${nombre}</td><td>${fmtInt(r.viajeros)}</td>${delta(pctVar(r.viajeros, r.viajerosPrev))}
          <td>${fmtInt(r.pern)}</td>${delta(pctVar(r.pern, r.pernPrev))}<td>${fmtDias(r.estancia)}</td>
          <td>${tipo === TODOS ? '—' : fmtPct(r.ocup)}</td><td>${fmtPct(r.ext)}</td></tr>`;
        filas++;
      }
    }
    html += '</tbody>';
    $('tabla-terr').innerHTML = filas ? html : '<tbody><tr><td class="empty">Sin datos publicados para esta combinación.</td></tr></tbody>';
    $('tabla-terr').querySelectorAll('button.link').forEach(b => b.addEventListener('click', () => {
      const tt = byId[b.dataset.id];
      if (tt.nivel === 'Región') { state.region = tt.nombre; state.prov = ''; state.dest = ''; }
      else if (tt.nivel === 'Provincia') { state.prov = tt.nombre; state.dest = ''; }
      else {
        state.region = tt.region; state.dest = tt.id;
        if (!state.prov && pais().etiquetaProvincia && tt.provincias.length === 1) state.prov = tt.provincias[0];
      }
      render();
      window.scrollTo({ top: 0, behavior: 'smooth' });
    }));
  }

  /** Infraestructuras (aeropuertos o puertos) del ámbito elegido. 'tipo' = { nivel, datos, plural }. */
  function infraAmbito(tid, tipo) {
    const t = byId[tid];
    const todas = terr.filter(a => a.nivel === tipo.nivel && delPais(a) && tipo.datos[a.id]);
    const ambito = state.region || paisNombre();
    const P = tipo.plural, p = P.toLowerCase();
    if (!state.region && !(sinRegion() && state.dest)) return { lista: todas, nota: `Todos los ${p} de ${paisNombre()}.` };
    const provs = t && t.nivel !== 'Región' ? (t.provincias || []) : null;
    let lista = provs && provs.length ? todas.filter(a => a.provincias.some(x => provs.includes(x))) : todas.filter(a => a.region === state.region);
    let nota = provs && provs.length
      ? (sinRegion() ? `${P} que dan servicio a ${t.nombre}.` : `${P} de ${provs.join(' y ')}.`)
      : `${P} de ${ambito}.`;
    if (!lista.length) {
      lista = sinRegion() ? todas : todas.filter(a => a.region === state.region);
      nota = lista.length
        ? `${provs && provs.length && !sinRegion() ? provs.join(' y ') : 'Este destino'} no tiene ${tipo.singular} propio: se muestran los de ${ambito}.`
        : `${ambito} no tiene ${p} con datos.`;
    }
    return { lista, nota };
  }
  const aeropuertosAmbito = tid => infraAmbito(tid, { nivel: 'Aeropuerto', datos: D.aereo, plural: 'Aeropuertos', singular: 'aeropuerto' });

  function pintarAereo(tid) {
    const hay = terr.some(a => a.nivel === 'Aeropuerto' && delPais(a));
    $('sec-aereo').style.display = hay ? '' : 'none';
    if (!hay) return;
    const y = state.anio;
    const { lista, nota } = aeropuertosAmbito(tid);
    $('aereo-nota').textContent = nota;

    const series = lista.map(a => D.aereo[a.id]);
    const meses = mesesUnion(series, y);
    const porAep = lista.map(a => ({ a, v: sumDisp(D.aereo[a.id], y, meses), vp: sumDisp(D.aereo[a.id], y - 1, meses) }))
      .filter(x => x.v != null).sort((p, q) => q.v - p.v);
    const tot = totalHomogeneo(series, y, meses);

    const nombreCorto = a => a.nombre.replace(/\s*\([A-Z]{3}\)$/, '');
    const kpis = [];
    const etiqueta = pais().etiquetaPasajeros || 'Pasajeros';
    $('tag-aereo').textContent = state.pais === 'es' ? 'AENA · Dataestur' : (pais().fuentes || '').split(',')[0];
    $('tit-pasajeros').textContent = `${etiqueta} por aeropuerto`;
    if (porAep.length > 1) kpis.push(kpi(`${etiqueta} (${periodoTxt(meses)})`, fmtCompact(tot.total), tot.delta, dPct));
    porAep.slice(0, porAep.length > MAX_AEROPUERTOS ? 3 : MAX_AEROPUERTOS)
      .forEach(x => kpis.push(kpi(nombreCorto(x.a), fmtCompact(x.v), pctVar(x.v, x.vp), dPct)));

    // Asientos programados (año seleccionado, incluye meses ya programados)
    const conectos = !state.region ? [D.conect[state.pais] || {}] : lista.map(a => D.conect[a.id] || {});
    const porPais = {}, porPaisPrev = {};
    for (const c of conectos) {
      for (const [p, s] of Object.entries(c)) {
        for (const [k, v] of Object.entries(s)) {
          if (k.startsWith(String(y))) porPais[p] = (porPais[p] || 0) + v;
          else if (k.startsWith(String(y - 1))) porPaisPrev[p] = (porPaisPrev[p] || 0) + v;
        }
      }
    }
    const nacional = paisNombre();
    const sumObj = (o, filtro) => Object.entries(o).filter(([p]) => filtro(p)).reduce((t, [, v]) => t + v, 0) || null;
    const nac = sumObj(porPais, p => p === nacional), nacP = sumObj(porPaisPrev, p => p === nacional);
    const int = sumObj(porPais, p => p !== nacional), intP = sumObj(porPaisPrev, p => p !== nacional);
    if (nac != null || int != null) {
      kpis.push(kpi(`Asientos nacionales ${y}`, fmtCompact(nac), pctVar(nac, nacP), dPct));
      kpis.push(kpi(`Asientos internacionales ${y}`, fmtCompact(int), pctVar(int, intP), dPct));
    }
    $('kpis-aereo').innerHTML = kpis.join('');

    if (!porAep.length || !meses.length) vacio('ch-pasajeros', 'Sin datos de pasajeros para este periodo.');
    else {
      const principales = porAep.slice(0, MAX_AEROPUERTOS);
      const resto = porAep.slice(MAX_AEROPUERTOS);
      const datasets = principales.map((x, i) => ({
        label: nombreCorto(x.a), data: MES_NUMS.map(m => D.aereo[x.a.id][ymKey(y, m)] ?? null),
        backgroundColor: PALETTE[i % PALETTE.length], borderRadius: 2,
      }));
      if (resto.length) datasets.push({
        label: `Resto (${resto.length} aeropuertos)`, backgroundColor: COLORS.resto, borderRadius: 2,
        data: MES_NUMS.map(m => resto.reduce((t, x) => t + (D.aereo[x.a.id][ymKey(y, m)] || 0), 0) || null),
      });
      chart('ch-pasajeros', {
        type: 'bar', data: { labels: MESES, datasets },
        options: {
          interaction: { mode: 'index', intersect: false }, scales: ejes(fmtCompact, true),
          plugins: { legend: { display: datasets.length > 1, position: 'bottom', labels: { boxWidth: 10 } }, tooltip: { callbacks: { label: c => `${c.dataset.label}: ${fmtInt(c.raw)}` } } },
        },
      });
    }

    // El mercado nacional se ve en el KPI; el gráfico muestra sólo los internacionales para que se aprecien.
    const top = Object.entries(porPais).filter(([p]) => p !== nacional).sort((a, b) => b[1] - a[1]).slice(0, 12);
    mostrarTarjeta('ch-asientos', state.pais === 'es' || Object.keys(D.conect).some(k => byId[k] && delPais(byId[k])));
    if (!top.length) vacio('ch-asientos', 'Sin vuelos internacionales programados en este periodo.');
    else chart('ch-asientos', {
      type: 'bar',
      data: { labels: top.map(t => t[0]), datasets: [{ label: 'Asientos', data: top.map(t => t[1]), backgroundColor: COLORS.a, borderRadius: 3 }] },
      options: { indexAxis: 'y', scales: ejesH(), plugins: { tooltip: { callbacks: { label: c => `${fmtInt(c.raw)} asientos en ${y}` } } } },
    });
  }

  function pintarCruceros(tid) {
    D.cruceros = D.cruceros || {};
    const hay = terr.some(x => x.nivel === 'Puerto' && delPais(x) && D.cruceros[x.id]);
    $('sec-cruceros').style.display = hay ? '' : 'none';
    if (!hay) return;
    const y = state.anio;
    $('tag-cruceros').textContent = state.pais === 'es' ? 'Puertos del Estado · Dataestur' : 'Autoridad Portuaria Dominicana · Banco Central';
    const { lista, nota } = infraAmbito(tid, { nivel: 'Puerto', datos: D.cruceros, plural: 'Puertos', singular: 'puerto' });
    const serieDe = (id, ind) => (D.cruceros[id] || {})[ind];
    const sCru = lista.map(x => serieDe(x.id, 'cruceristas')), sEsc = lista.map(x => serieDe(x.id, 'escalas_cruceros'));
    const meses = mesesUnion(sCru, y);
    const cru = totalHomogeneo(sCru, y, meses), esc = totalHomogeneo(sEsc, y, meses);
    const porPuerto = lista.map(x => ({ x, v: sumDisp(serieDe(x.id, 'cruceristas'), y, meses), vp: sumDisp(serieDe(x.id, 'cruceristas'), y - 1, meses) }))
      .filter(r => r.v).sort((a, b) => b.v - a.v);
    $('cruceros-nota').textContent = porPuerto.length ? nota : `${nota.replace(/\.$/, '')}: sin escalas de cruceros en ${y}.`;

    const kpis = [
      kpi(`Pasajeros de crucero (${periodoTxt(meses)})`, fmtCompact(cru.total), cru.delta, dPct),
      kpi('Escalas de cruceros', fmtInt(esc.total), esc.delta, dPct),
    ];
    if (cru.total && esc.total) kpis.push(kpi('Pasajeros por escala', fmtInt(cru.total / esc.total), null, dPct));
    porPuerto.slice(0, porPuerto.length > MAX_AEROPUERTOS ? 3 : 4).forEach(r => kpis.push(kpi(r.x.nombre, fmtCompact(r.v), pctVar(r.v, r.vp), dPct)));
    $('kpis-cruceros').innerHTML = kpis.join('');

    if (!porPuerto.length) { vacio('ch-cruceros', 'Sin escalas de cruceros en este periodo.'); vacio('ch-cruceros-evol', 'Sin escalas de cruceros en este periodo.'); return; }
    const principales = porPuerto.slice(0, MAX_AEROPUERTOS), resto = porPuerto.slice(MAX_AEROPUERTOS);
    const datasets = principales.map((r, i) => ({
      label: r.x.nombre, data: MES_NUMS.map(m => (serieDe(r.x.id, 'cruceristas') || {})[ymKey(y, m)] ?? null),
      backgroundColor: PALETTE[i % PALETTE.length], borderRadius: 2,
    }));
    if (resto.length) datasets.push({
      label: `Resto (${resto.length} puertos)`, backgroundColor: COLORS.resto, borderRadius: 2,
      data: MES_NUMS.map(m => resto.reduce((t, r) => t + ((serieDe(r.x.id, 'cruceristas') || {})[ymKey(y, m)] || 0), 0) || null),
    });
    chart('ch-cruceros', {
      type: 'bar', data: { labels: MESES, datasets },
      options: {
        interaction: { mode: 'index', intersect: false }, scales: ejes(fmtCompact, true),
        plugins: { legend: { display: datasets.length > 1, position: 'bottom', labels: { boxWidth: 10 } }, tooltip: { callbacks: { label: c => `${c.dataset.label}: ${fmtInt(c.raw)}` } } },
      },
    });

    // Total del ámbito, año elegido frente al anterior
    const totalMes = yy => MES_NUMS.map(m => {
      let t = null;
      for (const s of sCru) { const v = s && s[ymKey(yy, m)]; if (v != null) t = (t || 0) + v; }
      return t;
    });
    $('lg-cru-actual').textContent = y; $('lg-cru-anterior').textContent = y - 1;
    chart('ch-cruceros-evol', {
      type: 'line',
      data: {
        labels: MESES, datasets: [
          { label: String(y), data: totalMes(y), borderColor: COLORS.a, backgroundColor: COLORS.a, borderWidth: 2.5, tension: .3, pointRadius: 3 },
          { label: String(y - 1), data: totalMes(y - 1), borderColor: COLORS.b, backgroundColor: COLORS.b, borderWidth: 2, borderDash: [5, 4], tension: .3, pointRadius: 2 },
        ],
      },
      options: {
        interaction: { mode: 'index', intersect: false }, scales: ejes(fmtCompact),
        plugins: { tooltip: { callbacks: { label: c => `${c.dataset.label}: ${c.raw == null ? '—' : fmtInt(c.raw)} cruceristas` } } },
      },
    });
  }

  function pintarFrontur() {
    const f = D.frontur[state.region ? regionId(state.region) : state.pais];
    const hay = !!f && Object.keys(f).length > 0;
    $('sec-frontur').style.display = hay ? '' : 'none';
    if (!hay) return;
    const y = state.anio;
    const tur = f['Turista'] || {}, exc = f['Excursionista'] || {};
    const meses = mesesUnion(Object.values(tur), y);
    // Algunos países de origen sólo se publican algunos meses: se suma lo disponible y la variación
    // se calcula sólo con los publicados en ambos años.
    const T = totalHomogeneo(Object.values(tur), y, meses), E = totalHomogeneo(Object.values(exc), y, meses);
    $('kpis-frontur').innerHTML = [
      kpi(`Turistas internacionales (${periodoTxt(meses)})`, fmtCompact(T.total), T.delta, dPct),
      kpi('Excursionistas internacionales', fmtCompact(E.total), E.delta, dPct),
    ].join('');

    const filas = Object.entries(tur).map(([p, s]) => [p, sumDisp(s, y, meses), sumDisp(s, y - 1, meses)])
      .filter(r => r[1] != null).sort((a, b) => b[1] - a[1]);
    if (!filas.length) vacio('ch-frontur', 'Sin datos de Frontur para este periodo.');
    else chart('ch-frontur', {
      type: 'bar',
      data: {
        labels: filas.map(r => r[0]), datasets: [
          { label: String(y), data: filas.map(r => r[1]), backgroundColor: COLORS.a, borderRadius: 3 },
          { label: String(y - 1), data: filas.map(r => r[2]), backgroundColor: COLORS.b, borderRadius: 3 },
        ],
      },
      options: {
        indexAxis: 'y', interaction: { mode: 'index', intersect: false }, scales: ejesH(),
        plugins: { legend: { display: true, position: 'bottom', labels: { boxWidth: 10 } }, tooltip: { callbacks: { label: c => `${c.dataset.label}: ${fmtInt(c.raw)}` } } },
      },
    });
  }

  function pintarPie() {
    const act = new Date(D.actualizado);
    $('updated').textContent = `Datos actualizados el ${act.toLocaleDateString('es-ES', { day: 'numeric', month: 'long', year: 'numeric' })}`;
    const f = D.fuentes || {};
    const ult = k => (f[k] && f[k].ultimo_mes) || '—';
    let txt = `Último mes disponible · España: hoteles ${ult('EOH_PROV_DL')}, apartamentos, campings y rural ${ult('EOAP_PROVINCIA_DL')}, ` +
      `AENA ${ult('AENA_DESTINOS_DL')}, cruceros ${ult('PUERTOS_DL')}, Frontur ${ult('FRONTUR_DL')}.`;
    if (f.DATATUR_70_CENTROS) txt += ` México (DataTur): ${ult('DATATUR_70_CENTROS')}.`;
    if (f.BCRD_OCUPACION_ZONAS) txt += ` República Dominicana (Banco Central): ocupación ${ult('BCRD_OCUPACION_ZONAS')}, cruceros ${ult('BCRD_LLEGADAS_MARITIMAS')}.`;
    $('disponibilidad').textContent = txt;
  }

  // ------------------------------------------------------------ render
  let renderId = 0;
  async function render(updateHash = true) {
    const id = ++renderId;
    if (state.prov && !state.region) state.region = regionDeProv(state.prov) || '';
    if (!state.region && !pais().totalNacional) state.region = regiones()[0] || '';
    // En países sin total nacional (México) la tabla compara todos sus destinos: se cargan todas sus regiones.
    const aCargar = !pais().totalNacional ? terr.filter(t => t.nivel === 'Región' && delPais(t)).map(t => t.id)
      : state.region ? [regionId(state.region)] : [];
    if (aCargar.length) {
      document.body.classList.add('cargando');
      try { await Promise.all(aCargar.map(cargarRegion)); }
      catch (e) { console.error(e); }
      finally { document.body.classList.remove('cargando'); }
      if (id !== renderId) return;   // el usuario cambió el filtro mientras se cargaba
    }
    normalizarEstado();
    pintarFiltros();
    const tid = territorioActual();
    pintarCabecera(tid);
    pintarAlojamiento(tid);
    pintarAereo(tid);
    pintarCruceros(tid);
    pintarFrontur();
    if (updateHash) writeHash();
  }

  readHash();
  pintarPie();
  render();
})();
