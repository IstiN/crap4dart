/// Static assets for the interactive map viewer: cytoscape.js + dagre
/// with two tabs (whole-code import map and FSM machines), shared
/// toolbar (fit, scope zoom, uncovered highlight, search) and hover
/// tooltips.
library;

/// Head scripts and styles (CDN: cytoscape, dagre, cytoscape-dagre).
const fsmViewerHead = '''
<script src="https://cdn.jsdelivr.net/npm/cytoscape@3.30.2/dist/cytoscape.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/dagre@0.8.5/dist/dagre.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/cytoscape-dagre@2.5.0/cytoscape-dagre.min.js"></script>
<script type="module">
import mermaid from 'https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs';
window.mermaidReady = mermaid.run();
</script>
<style>
.cyView { width: 100%; height: 82vh; border: 1px solid #ddd;
  background: #fcfcfe; }
#fsmTooltip {
  position: fixed; display: none; z-index: 9999; max-width: 460px;
  background: #1e1e1e; color: #eee; padding: 10px 12px; border-radius: 6px;
  font: 12px/1.5 monospace; pointer-events: none; white-space: pre-wrap;
}
#fsmSelected { font: 13px monospace; color: #0366d6; }
#fsmToolbar { margin: 8px 0; font: 13px sans-serif; }
#fsmToolbar button, #fsmToolbar select, #fsmToolbar input {
  font: 13px sans-serif; }
.fsmLegend span { padding: 2px 8px; border-radius: 4px; margin-right: 6px; }
</style>
''';

/// Interaction script: tab switching, lazy cytoscape init, toolbar.
const fsmViewerScript = '''
<script>
(function() {
  var data = window.viewerData;
  var instances = {};
  var active = 'code';
  var tooltip = document.getElementById('fsmTooltip');
  var selected = document.getElementById('fsmSelected');
  function infoText(info) {
    var lines = [info.label, 'anchor: ' + info.anchor,
      'coverage: ' + info.coverage];
    if (info.initial) lines.push('entry point (main)');
    if (info.neverEmitted) lines.push('NEVER EMITTED');
    if (info.entry.length) lines.push('entry: ' + info.entry.join(', '));
    if (info.incoming.length) {
      lines.push('in:  ' + info.incoming.join('\\n     '));
    }
    if (info.outgoing.length) {
      lines.push('out: ' + info.outgoing.join('\\n     '));
    }
    return lines.join('\\n');
  }
  var style = [
    {selector: 'node', style: {
      'label': 'data(label)', 'text-valign': 'center',
      'text-halign': 'center', 'font-size': 11,
      'shape': 'round-rectangle', 'width': 'label', 'height': 'label',
      'padding': '8px', 'background-color': '#ffffff',
      'border-width': 1.5, 'border-color': '#667788'
    }},
    {selector: 'node.machine', style: {
      'label': 'data(label)', 'text-valign': 'top',
      'text-halign': 'center', 'font-size': 13, 'font-weight': 'bold',
      'shape': 'round-rectangle', 'background-color': '#f2f3f7',
      'background-opacity': 0.5, 'border-style': 'dashed',
      'border-color': '#99a3b3', 'padding': '16px'
    }},
    {selector: 'node.uncovered', style: {
      'background-color': '#ffcccc', 'border-color': '#cc0000',
      'border-width': 2.5
    }},
    {selector: 'node.partial', style: {
      'background-color': '#fff3cd', 'border-color': '#b89b3e'
    }},
    {selector: 'node.unknown', style: {
      'background-color': '#eeeeee', 'border-color': '#999999'
    }},
    {selector: 'node.initial', style: {'border-width': 3,
      'border-color': '#2c7a2c'}},
    {selector: 'node.cycle', style: {
      'border-color': '#e07b00', 'border-width': 2.5,
      'border-style': 'dashed'
    }},
    {selector: 'node.pseudo', style: {
      'background-color': '#fdf6e3', 'border-style': 'dotted',
      'font-style': 'italic', 'font-size': 10
    }},
    {selector: 'edge', style: {
      'label': 'data(label)', 'font-size': 9,
      'text-background-color': '#fcfcfe', 'text-background-opacity': 0.9,
      'text-background-padding': '2px',
      'curve-style': 'bezier', 'target-arrow-shape': 'triangle',
      'arrow-scale': 1.1, 'line-color': '#8899aa',
      'target-arrow-color': '#8899aa', 'width': 1
    }},
    {selector: '.dimmed', style: {'opacity': 0.1}},
    {selector: '.highlighted', style: {'border-width': 4,
      'border-color': '#cc0000'}}
  ];
  function bind(cy) {
    cy.on('mousemove', 'node[!machine]', function(e) {
      var info = data.nodeInfo[e.target.id()];
      if (!info) return;
      tooltip.textContent = infoText(info);
      tooltip.style.display = 'block';
      tooltip.style.left = (e.originalEvent.clientX + 16) + 'px';
      tooltip.style.top = (e.originalEvent.clientY + 16) + 'px';
    });
    cy.on('mouseout', 'node', function() {
      tooltip.style.display = 'none';
    });
    cy.on('tap', 'node', function(e) {
      var info = data.nodeInfo[e.target.id()];
      if (info) {
        selected.textContent = info.label + ' — ' + info.anchor +
          ' — ' + info.coverage;
      }
    });
  }
  function makeCy(mode) {
    var cy = cytoscape({
      container: document.getElementById(mode === 'code' ? 'cyCode' : 'cyFsm'),
      elements: mode === 'code' ? data.codeElements : data.fsmElements,
      wheelSensitivity: 0.2,
      style: style,
      layout: mode === 'code'
        ? {name: 'preset', positions: data.codePositions, padding: 24}
        : {name: 'dagre', rankDir: 'TB', nodeSep: 14, rankSep: 50,
            padding: 24, spacingFactor: 1.05}
    });
    bind(cy);
    // Trackpad-friendly navigation: wheel = pan on both axes,
    // Ctrl/Cmd+wheel = zoom (cytoscape's default zoom-on-wheel swallows
    // horizontal swipes).
    var container = cy.container();
    container.addEventListener('wheel', function(e) {
      e.preventDefault();
      if (e.ctrlKey || e.metaKey) {
        var factor = e.deltaY > 0 ? 0.9 : 1.1;
        cy.zoom({level: cy.zoom() * factor,
          renderedPosition: {x: e.offsetX, y: e.offsetY}});
      } else {
        cy.panBy({x: -e.deltaX * 1.5, y: -e.deltaY * 1.5});
      }
    }, {passive: false});
    document.getElementById('fsmZoomIn').onclick = function() {
      cy.zoom({level: cy.zoom() * 1.25,
        renderedPosition: {x: container.clientWidth / 2,
          y: container.clientHeight / 2}});
    };
    document.getElementById('fsmZoomOut').onclick = function() {
      cy.zoom({level: cy.zoom() * 0.8,
        renderedPosition: {x: container.clientWidth / 2,
          y: container.clientHeight / 2}});
    };
    return cy;
  }
  function cy() { return instances[active]; }
  function ensure() {
    if (!instances[active]) {
      instances[active] = makeCy(active);
      var scope = document.getElementById('fsmScope');
      scope.innerHTML = '<option value="">All</option>';
      var list = active === 'code' ? data.groupList : data.machineList;
      list.forEach(function(item) {
        var option = document.createElement('option');
        option.value = item.id;
        option.textContent = item.label;
        scope.appendChild(option);
      });
    }
    return instances[active];
  }
  window.fsmActivate = function(mode) {
    active = mode;
    document.getElementById('cyCode').style.display =
      mode === 'code' ? 'block' : 'none';
    document.getElementById('cyFsm').style.display =
      mode === 'fsm' ? 'block' : 'none';
    document.getElementById('codeTab').style.fontWeight =
      mode === 'code' ? 'bold' : 'normal';
    document.getElementById('fsmTab').style.fontWeight =
      mode === 'fsm' ? 'bold' : 'normal';
    ensure().fit(null, 24);
  };
  function init() {
    if (typeof cytoscape !== 'function') return setTimeout(init, 300);
    cytoscape.use(window.cytoscapeDagre);
    document.getElementById('fsmFit').onclick = function() {
      ensure().fit(null, 24);
    };
    document.getElementById('fsmScope').onchange = function() {
      var id = this.value;
      if (!id) { ensure().fit(null, 24); return; }
      var node = cy().getElementById(id);
      cy().fit(node.descendants().union(node), 40);
    };
    document.getElementById('fsmSearch').oninput = function() {
      var query = this.value.toLowerCase();
      cy().nodes('[!machine]').forEach(function(n) {
        n.toggleClass('dimmed',
          query.length > 0 &&
          n.data('label').toLowerCase().indexOf(query) < 0);
      });
    };
    document.getElementById('fsmUncovered').onclick = function() {
      var on = this.dataset.active === '1';
      this.dataset.active = on ? '0' : '1';
      this.textContent = on ? 'Highlight uncovered' : 'Show all';
      cy().nodes('[!machine]').forEach(function(n) {
        n.removeClass('dimmed highlighted');
        if (on) return;
        if (n.hasClass('uncovered')) { n.addClass('highlighted'); }
        else { n.addClass('dimmed'); }
      });
      cy().edges().forEach(function(e) {
        if (on) { e.removeClass('dimmed'); return; }
        var red = e.source().hasClass('uncovered') ||
          e.target().hasClass('uncovered');
        e.toggleClass('dimmed', !red);
      });
    };
    window.fsmActivate('code');
  }
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
</script>
''';
