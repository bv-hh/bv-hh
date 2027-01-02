import "@hotwired/turbo-rails"
import "@popperjs/core"
import "bootstrap"

import "chartkick"
import "Chart.bundle"

import "controllers"

document.addEventListener("turbo:load", function() {
  let tooltipelements = document.querySelectorAll("[data-bs-toggle='tooltip']");
  tooltipelements.forEach((el) => {
    new bootstrap.Tooltip(el);
  });
  initSearch();
  showCurrentDistrictPage();
});

document.addEventListener("turbo:before-cache", function () {
  $('[data-bs-toggle="tooltip"]').tooltip('hide');
});

// On a phone the row of the Bezirk's pages is wider than the screen: scroll it
// sideways to the current one.
function showCurrentDistrictPage() {
  const link = document.querySelector(".district-nav [aria-current]");
  if (!link) return;

  const row = link.closest(".navbar-nav");
  const offset = link.getBoundingClientRect().left - row.getBoundingClientRect().left;
  row.scrollLeft += offset - (row.clientWidth - link.offsetWidth) / 2;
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
      notFound: function(query) {
        var searchUri = searchSource.replace('QUERY', encodeURIComponent(query.query));
        var emplate = '<div class="nothing-found">Nach <a href="' + searchUri + '">'; template += '"' + query.query + '" in allen Drucksachen suchen';
        template += '</a> (Enter)</div>';
        return template;
      },
      suggestion: function(suggestion) {
        var template = '<div class="suggestion"><span class="title">' + suggestion.title + '</span> <br/>';
        if (suggestion.excerpt != null) {
          template += '<span class="excerpt">' + suggestion.excerpt + '</span> <br/>';
        }

        template += '<span class="meta"><span class="district">' + suggestion.district + '</span> <span class="kind"> / ' + suggestion.kind + '</span>';
        template += ' <span class="number">' + suggestion.number + '</span></span></div>'

        return template;
      }
    },
  }, {
    name: 'minutes',
    display: 'title',
    source: minutes,
    limit: 10,
    templates: {
      notFound: function(query) {
        var searchUri = searchSource.replace('QUERY', encodeURIComponent(query.query));
        var template = '<div class="nothing-found">Nach <a href="' + searchUri + '">';
        template += '"' + query.query + '" in allen Protokollen suchen';
        template += '</a> (Enter)</div>';
        return template;
      },
      suggestion: function(suggestion) {
        var template = '<div class="suggestion"><span class="title">' + suggestion.title + '</span> <br/>';
        if (suggestion.excerpt != null) {
          template += '<span class="excerpt">' + suggestion.excerpt + '</span> <br/>';
        }

        template += '<span class="meta"><span class="district">' + suggestion.district + '</span> <span class="meeting"> / ' + suggestion.meeting + '</span>';
        template += ' <span class="date">' + suggestion.date + '</span></span></div>'

        return template;
      }
    },
  });

  typeahead.on('typeahead:select', function(ev, suggestion) {
    window.location = suggestion.path;
  });

};
