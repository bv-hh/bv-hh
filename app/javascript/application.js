import "@hotwired/turbo-rails"
import "@popperjs/core"
import "bootstrap"

import "chartkick"
import "Chart.bundle"

import "controllers"
import { escape, escapeText } from "lib/html"

document.addEventListener("turbo:load", function() {
  let tooltipelements = document.querySelectorAll("[data-bs-toggle='tooltip']");
  tooltipelements.forEach((el) => {
    new bootstrap.Tooltip(el);
  });
  initSearch();
});

document.addEventListener("turbo:before-cache", function () {
  $('[data-bs-toggle="tooltip"]').tooltip('hide');

  // Otherwise the menu is open again on the way back to the page.
  document.querySelectorAll(".site-header .navbar-collapse").forEach((el) => el.classList.remove("show"));
  document.querySelectorAll(".site-header [data-bs-toggle='collapse']").forEach((el) => {
    el.classList.add("collapsed");
    el.setAttribute("aria-expanded", "false");
  });
});

// The search button of the navigation, on a page with a search field of its own.
document.addEventListener("click", function (event) {
  if (event.target.closest("[data-focus-search]")) document.getElementById("hero-search").focus();
});

// The typeahead inserts what its templates return as HTML, and the query may
// come from a link (?q=).
function searchAllTemplate(searchSource, query, what) {
  const uri = searchSource.replace("QUERY", encodeURIComponent(query));

  return `<div class="nothing-found">Nach <a href="${escape(uri)}">"${escape(query)}" in allen ${what} suchen</a> (Enter)</div>`;
}

function suggestionTemplate(suggestion, meta) {
  const excerpt = suggestion.excerpt == null ? "" : `<span class="excerpt">${escapeText(suggestion.excerpt)}</span> <br/>`;

  return `<div class="suggestion"><span class="title">${escapeText(suggestion.title)}</span> <br/>${excerpt}` +
    `<span class="meta"><span class="district">${escapeText(suggestion.district)}</span> ${meta}</span></div>`;
}

function initSearch() {
  var documentsSuggestSource = $('input.search-input').data('suggest-documents');
  var minutesSuggestSource = $('input.search-input').data('suggest-minutes');
  var searchSource = $('input.search-input').data('search');

  var documents = new Bloodhound({
      datumTokenizer: Bloodhound.tokenizers.obj.whitespace('title'),
      queryTokenizer: Bloodhound.tokenizers.whitespace,
      remote: {
        url: documentsSuggestSource,
        wildcard: 'QUERY'
      }
  });

  var minutes = new Bloodhound({
      datumTokenizer: Bloodhound.tokenizers.obj.whitespace('title'),
      queryTokenizer: Bloodhound.tokenizers.whitespace,
      remote: {
        url: minutesSuggestSource,
        wildcard: 'QUERY'
      }
   });

  let typeahead = $('input.search-input').typeahead({highlight: true, hint: false}, {
    name: 'documents',
    display: 'title',
    source: documents,
    limit: 10,
    templates: {
      notFound: ({ query }) => searchAllTemplate(searchSource, query, "Drucksachen"),
      suggestion: (suggestion) => suggestionTemplate(suggestion,
        `<span class="kind"> / ${escapeText(suggestion.kind)}</span> <span class="number">${escapeText(suggestion.number)}</span>`),
    },
  }, {
    name: 'minutes',
    display: 'title',
    source: minutes,
    limit: 10,
    templates: {
      notFound: ({ query }) => searchAllTemplate(searchSource, query, "Protokollen"),
      suggestion: (suggestion) => suggestionTemplate(suggestion,
        `<span class="meeting"> / ${escapeText(suggestion.meeting)}</span> <span class="date">${escapeText(suggestion.date)}</span>`),
    },
  });

  typeahead.on('typeahead:select', function(ev, suggestion) {
    window.location = suggestion.path;
  });

};
