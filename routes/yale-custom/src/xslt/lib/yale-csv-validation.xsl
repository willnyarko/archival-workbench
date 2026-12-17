<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map" xmlns:csv="urn:yale:csv:1" xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local" exclude-result-prefixes="#all">
  <xsl:include href="aspace-limits.xsl"/>
  <xsl:function name="m:header-issues" as="element(issue)*">
    <xsl:param name="t" as="element(csv:table)"/>
    <xsl:variable name="codes" select="m:csv-headers($t)"/>
    <xsl:if test="$t/@malformed='true'"><xsl:sequence select="m:issue('csv-quotes',(),'', $t,map{})"/></xsl:if>
    <xsl:if test="count($t/csv:record) lt 2"><xsl:sequence select="m:issue('labels-missing',2,'',$t,map{})"/></xsl:if>
    <xsl:for-each select="$m:fields[@required='true']/@code[not(.=$codes)]">
      <xsl:sequence select="m:issue('headers-missing',1,.,$t,map{})"/>
    </xsl:for-each>
    <xsl:for-each-group select="$codes[map:contains($m:catalog,.)]" group-by=".">
      <xsl:if test="count(current-group()) gt 1"><xsl:sequence select="m:issue('headers-duplicate',1,.,$t,map{})"/></xsl:if>
    </xsl:for-each-group>
    <xsl:for-each select="$t/csv:record[position() gt 1][@number=2 or csv:field[normalize-space()]][count(csv:field) != count($codes)]">
      <xsl:sequence select="m:issue('csv-width',xs:integer(@number),'',$t,map{'value':count(csv:field),'expected':count($codes)})"/>
    </xsl:for-each>
  </xsl:function>

  <!-- The same date and extent rules apply to a component or the file-wide collection.
       The prefix and source rows only locate the finding in the original sheet. -->
  <xsl:function name="m:description-issues" as="element(issue)*">
    <xsl:param name="v" as="map(*)"/><xsl:param name="prefix" as="xs:string"/>
    <xsl:param name="rows" as="map(*)*"/><xsl:param name="t" as="element(csv:table)"/>
    <xsl:variable name="issue" select="function($id,$code,$facts) {
      let $key := $prefix || $code return m:issue($id,(($rows[exists(?v($key))]?n)[1],$rows[1]?n,3)[1],$key,$t,$facts)}"/>
    <xsl:for-each select="('begin','end')">
      <xsl:variable name="end" select="."/>
      <xsl:variable name="year" select="string($v('year_' || $end))"/>
      <xsl:variable name="month" select="string($v('month_' || $end))"/>
      <xsl:variable name="day" select="string($v('day_' || $end))"/>
      <xsl:variable name="invalid" select="m:invalid-date-part($year,$month,$day)"/>
      <xsl:if test="$invalid">
        <xsl:sequence select="$issue('date-parts',$invalid || '_' || $end,map{})"/>
      </xsl:if>
    </xsl:for-each>
    <xsl:if test="$v?year_end and not($v?year_begin)"><xsl:sequence select="$issue('date-end-only','year_end',map{})"/></xsl:if>
    <xsl:if test="$v?date_type and not($v?date_expr or $v?year_begin) and not($v?depth = '0')">
      <xsl:sequence select="$issue('date-type-empty','date_type',map{})"/>
    </xsl:if>
    <xsl:if test="exists($v?extent_no) != exists($v?extent_unit)"><xsl:sequence select="$issue('extent-pair',if ($v?extent_no) then 'extent_no' else 'extent_unit',map{})"/></xsl:if>
    <xsl:if test="$v?extent_no and (if ($v?extent_no castable as xs:decimal) then xs:decimal($v?extent_no) lt 0 else true())">
      <xsl:sequence select="$issue('extent-number','extent_no',map{'value':$v?extent_no})"/>
    </xsl:if>
  </xsl:function>
  <xsl:function name="m:row-issues" as="element(issue)*">
    <xsl:param name="r" as="map(*)"/><xsl:param name="previous" as="xs:integer?"/>
    <xsl:param name="t" as="element(csv:table)"/><xsl:param name="prepare" as="xs:boolean"/>
    <xsl:variable name="v" select="$r?v"/>
    <xsl:variable name="codes" select="map:keys($v)"/>
    <xsl:variable name="issue" select="function($id,$k,$facts){m:issue($id,$r?n,$k,$t,$facts)}"/>
    <xsl:variable name="component" select="$codes[$m:catalog(.)/@scope='component']"/>
    <xsl:variable name="depth" select="if (matches(string($v?depth),'^[0-9]+$')) then xs:integer($v?depth) else ()"/>
    <xsl:choose>
      <xsl:when test="exists($component) and (empty($depth) or $depth gt $m:settings?maximum_depth)">
        <xsl:sequence select="$issue('depth-invalid','depth',map{'value':$v?depth,'maximum':$m:settings?maximum_depth})"/>
      </xsl:when>
      <xsl:when test="$depth=0">
        <xsl:if test="empty($previous)"><xsl:sequence select="$issue('continuation-orphan','depth',map{})"/></xsl:if>
        <xsl:if test="not($v?date_expr or $v?year_begin)"><xsl:sequence select="$issue('continuation-empty','date_expr',map{})"/></xsl:if>
        <xsl:for-each select="$component[not(.=('depth','date_type','date_expr','year_begin','month_begin','day_begin','year_end','month_end','day_end'))]">
          <xsl:sequence select="$issue('continuation-content',.,map{})"/>
        </xsl:for-each>
      </xsl:when>
      <xsl:when test="$depth gt 0">
        <xsl:if test="empty($previous) and $depth!=1"><xsl:sequence select="$issue('depth-first','depth',map{'value':$depth})"/></xsl:if>
        <xsl:if test="$depth gt $previous+1"><xsl:sequence select="$issue('depth-skip','depth',map{'value':$depth,'previous':$previous})"/></xsl:if>
        <xsl:if test="not(map:contains($m:levels,string($v?level)))"><xsl:sequence select="$issue('level-invalid','level',map{'value':$v?level,'allowed':string-join(sort(map:keys($m:levels)),', ')})"/></xsl:if>
        <xsl:if test="$v?series_no and ($v?level!='series' or not(matches($v?series_no,'^[0-9]+$')))">
          <xsl:sequence select="$issue(if ($v?level='series') then 'series-invalid' else 'series-ignored','series_no',map{'value':$v?series_no})"/>
        </xsl:if>
      </xsl:when>
    </xsl:choose>
    <xsl:for-each select="$codes">
      <xsl:variable name="k" select="."/><xsl:variable name="value" select="$v($k)"/>
      <xsl:variable name="kind" select="string($m:catalog($k)/@kind)"/>
      <xsl:variable name="list" select="$m:vocabularies($kind)"/>
      <xsl:if test="$r?raw($k) != $value"><xsl:sequence select="$issue('fixed',$k,map{'before':$r?raw($k),'after':$value})"/></xsl:if>
      <xsl:choose>
        <xsl:when test="$kind='source-list' and empty($r?details($k))"><xsl:sequence select="$issue('source-list-invalid',$k,map{})"/></xsl:when>
        <xsl:when test="$kind='source-list' and not($depth gt 0) and
          ($r?details($k)?*[?scope='component'] => exists() or ($k='container_details' and exists($r?details($k)?*)))">
          <xsl:sequence select="$issue('detail-without-component',$k,map{})"/>
        </xsl:when>
        <xsl:when test="$kind='title' and not(m:yale-title-markup-valid($value))"><xsl:sequence select="$issue('title-markup',$k,map{})"/></xsl:when>
        <xsl:when test="exists($list) and $kind!='level' and not(map:contains($list,$value))">
          <xsl:variable name="choices" as="element(choice)*"><xsl:for-each select="sort(map:keys($list))"><choice code="{.}" label="{$list(.)?display}"/></xsl:for-each></xsl:variable>
          <xsl:sequence select="if ($kind='extent-unit') then $issue('extent-unit',$k,map{'value':$value})
            else $issue('vocabulary-invalid',$k,map{'value':$value,'choices':$choices})"/>
        </xsl:when>
        <xsl:when test="$prepare and ($k=('top_barcode','child_barcode','top_location','child_location') or
          ($k='container_details' and exists($r?details($k)?*[?type='item_barcode' or ?barcode or ?location or ?containerid]))
          or ($k=('top_type','child_type') and $value='item_barcode'))">
          <xsl:sequence select="$issue('source-ignored',$k,map{})"/>
        </xsl:when>
      </xsl:choose>
    </xsl:for-each>
    <xsl:sequence select="m:description-issues($v,'',$r,$t)"/>
  </xsl:function>
  <xsl:template name="m:evaluate-csv" as="element(evaluation)">
    <xsl:param name="source" as="xs:string"/><xsl:param name="operation" as="xs:string"/>
    <xsl:variable name="table" select="m:parse-csv-uri($source)"/>
    <xsl:variable name="headers" select="m:header-issues($table)"/>
    <xsl:variable name="rows" select="if (empty($headers)) then m:rows($table) else ()"/>
    <xsl:variable name="collection" select="m:collection-data($rows)"/>
    <xsl:variable name="entry" as="element(issue)*">
      <xsl:sequence select="$headers"/>
      <xsl:if test="empty($headers)">
        <xsl:if test="empty($rows)"><xsl:sequence select="m:issue('csv-empty',(),'', $table,map{})"/></xsl:if>
        <xsl:for-each select="map:keys($collection)">
          <xsl:variable name="k" select="."/>
          <xsl:variable name="conflict" select="$rows[?v($k) != $collection($k)][1]"/>
          <xsl:if test="exists($conflict)"><xsl:sequence select="m:issue('collection-conflict',$conflict?n,$k,$table,
            map{'value':$collection($k) || ' / ' || $conflict?v($k)})"/></xsl:if>
        </xsl:for-each>
        <xsl:iterate select="$rows">
          <xsl:param name="previous" as="xs:integer?" select="()"/>
          <xsl:sequence select="m:row-issues(.,$previous,$table,$operation=('prepare','preflight'))"/>
          <xsl:next-iteration><xsl:with-param name="previous" select="if (matches(string(?v?depth),'^[1-9][0-9]*$')) then xs:integer(?v?depth) else $previous"/></xsl:next-iteration>
        </xsl:iterate>
        <xsl:sequence select="m:description-issues(m:collection-description($collection),'col_',$rows,$table)"/>
      </xsl:if>
    </xsl:variable>
    <xsl:variable name="record" select="if (empty($entry[@severity='error'])) then
      m:csv-record($rows,$collection,if ($operation='marc') then map{} else $m:defaults) else ()"/>
    <xsl:variable name="issues" as="element(issue)*">
      <xsl:sequence select="$entry"/>
      <xsl:if test="$record">
        <xsl:variable name="defaults" select="map{'collection_name':$m:defaults?collection_name, 'call_number':string($record/car:resource/car:identifier[1]),
          'col_date_expr':$m:defaults?date_expression, 'col_extent_no':$m:defaults?extent_number || ' ' || $m:defaults?extent_unit,
          'col_language':$m:defaults?language, 'fa_language':$m:defaults?finding_aid_language, 'fa_script':$m:defaults?finding_aid_script}"/>
        <xsl:for-each select="$m:fields/@code/string()[map:contains($defaults,.)][not(map:contains($collection,.))]
          [not(.='col_date_expr' and $collection?col_year_begin)]">
          <xsl:sequence select="if ($operation='marc')
            then m:issue('marc-missing',3,.,$table,map{'label':m:field-label(.,$table)})
            else m:issue('placeholder',3,.,$table,map{'value':$defaults(.)})"/>
        </xsl:for-each>
        <xsl:sequence select="m:canonical-issues($record,$table)"/>
        <xsl:if test="$operation=('prepare','preflight')"><xsl:sequence select="m:aspace-limits($record,$table)"/></xsl:if>
      </xsl:if>
    </xsl:variable>
    <evaluation>
      <xsl:call-template name="m:make-report">
        <xsl:with-param name="source" select="$source"/><xsl:with-param name="format" select="'yale-custom-csv'"/>
        <xsl:with-param name="issues" select="$issues"/><xsl:with-param name="canonical-checked" select="exists($record)"/>
        <xsl:with-param name="entry-checked" select="empty($headers)"/>
        <xsl:with-param name="format-checks" select="if ($record and $operation=('prepare','preflight')) then m:limit-check($issues) else ()"/>
        <xsl:with-param name="components" select="count($rows[matches(string(?v?depth),'^[1-9][0-9]*$')])"/>
      </xsl:call-template>
      <xsl:sequence select="$record"/>
    </evaluation>
  </xsl:template>
</xsl:stylesheet>
