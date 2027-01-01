// What a column of a `.sortable` table holds, and how it sorts and searches.
//
// DataTables 3 takes only ISO 8601 strings for dates, and compares accented text
// by the reader's locale. These are the rules of DataTables 1.10.10, which this
// app's tables have always sorted by, so that their order stays the same.
(function() {
  // what counts as no value
  const empty = function(d) { return !d || d === '-'; };
  // Repeated, so that removing one tag cannot leave another behind. The result is
  // only compared and searched, never put back into the page.
  const stripTags = function(d) {
    let previous;
    let text = d;
    do {
      previous = text;
      text = text.replace(/<.*?>/g, '');
    } while (text !== previous);
    return text;
  };
  const oneLine = function(d) { return d.replace(/[\r\n]/g, ' '); };
  // without currency signs and thousands separators
  const stripFormatting = function(d) { return d.replace(/[',$£€¥%\u2009\u202F\u20BD\u20a9\u20BArfk]/gi, ''); };

  const isNumber = function(d) {
    return empty(d) || (!isNaN(parseFloat(d)) && isFinite(d));
  };
  const isDate = function(d) {
    // V8 reads `$245.12` or `10%` as a date, so ask for a word character at both ends
    if (d && !(/^[\w+-]/.test(d) && /[\w+-]$/.test(d))) return false;
    return empty(d) || !isNaN(Date.parse(d));
  };

  // A type for numbers, which `clean` finds inside the value. Empty values go first.
  const numberType = function(clean, search) {
    return {
      fits: function(d) { return empty(d) || isNumber(clean(d)); },
      order: { pre: function(d) { return empty(d) ? -Infinity : clean(d) * 1; } },
      search: search
    };
  };
  const searchHtml = function(d) { return stripTags(oneLine(d)); };

  // The first of these which fits every value of a column is its type
  const types = {
    'sortable-num': numberType(function(d) { return d; }),
    'sortable-date': {
      fits: isDate,
      order: { pre: function(d) { return Date.parse(d) || 0; } }
    },
    'sortable-num-fmt': numberType(stripFormatting),
    'sortable-html-num': numberType(stripTags, searchHtml),
    'sortable-html-num-fmt': numberType(function(d) { return stripFormatting(stripTags(d)); }, searchHtml)
  };

  // A search matches accented letters only as they are typed
  DataTable.util.diacritics(function(value) { return value; });

  Object.keys(types).forEach(function(name) {
    DataTable.type(name, { order: types[name].order, search: types[name].search });
  });
  DataTable.type('sortable-html', {
    order: { pre: function(d) { return empty(d) ? '' : stripTags(d).toLowerCase(); } },
    search: searchHtml
  });
  DataTable.type('sortable-text', {
    order: { pre: function(d) { return empty(d) ? '' : d.toLowerCase(); } },
    search: oneLine
  });

  const columnType = function(values) {
    if (values.length === 0) return 'sortable-text';

    const fitting = Object.keys(types).find(function(name) { return values.every(types[name].fits); });
    if (fitting) return fitting;

    // one value with a tag in it, or with nothing in it, is enough
    const isHtml = values.some(function(d) { return empty(d) || d.indexOf('<') !== -1; });
    return isHtml ? 'sortable-html' : 'sortable-text';
  };

  // The `columnDefs` which give each column of this table its type
  window.sortableColumnTypes = function(table) {
    if (!table.tHead) return [];

    const count = Array.from(table.tHead.rows[0].cells).reduce(function(sum, cell) { return sum + cell.colSpan; }, 0);
    const rows = Array.from(table.tBodies).flatMap(function(body) { return Array.from(body.rows); });

    return Array.from({ length: count }, function(_, column) {
      const values = rows.map(function(row) { return row.cells[column] ? row.cells[column].innerHTML.trim() : ''; });
      return { targets: column, type: columnType(values) };
    });
  };
})();
