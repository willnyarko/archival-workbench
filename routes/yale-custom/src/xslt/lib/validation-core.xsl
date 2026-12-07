<?xml version='1.0' encoding='UTF-8'?>
<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:map="http://www.w3.org/2005/xpath-functions/map" xmlns:csv="urn:yale:csv:1" xmlns:car="urn:yale:canonical-archival-record:1" xmlns:m="urn:yale:bulk-import-workflow:local" version="3.0" exclude-result-prefixes="xs map csv car m">
  <xsl:variable name="m:messages" select="doc('../../vocabularies/messages.xml')/messages"/>
  <xsl:function name="m:failure-issue" as="element(issue)">
    <xsl:param name="code" as="xs:QName"/>
    <xsl:variable name="key" select="string(($m:messages/message[local-name-from-QName($code) = tokenize(@causes, ' ')]/@key, 'input-unreadable')[1])"/>
    <xsl:sequence select="m:issue($key, (), '', (), map{})"/>
  </xsl:function>
  <xsl:function name="m:ui" as="xs:string">
    <xsl:param name="key" as="xs:string"/>
    <xsl:sequence select="string($m:messages/text[@key = $key])"/>
  </xsl:function>
  <xsl:function name="m:message-text" as="xs:string">
    <xsl:param name="template" as="xs:string"/>
    <xsl:param name="values" as="map(*)"/>
    <xsl:variable name="parts" as="xs:string*">
      <xsl:analyze-string select="$template" regex="\{{([a-z-]+)\}}">
        <xsl:matching-substring>
          <xsl:sequence select="string($values(regex-group(1)))"/>
        </xsl:matching-substring>
        <xsl:non-matching-substring>
          <xsl:sequence select="string(.)"/>
        </xsl:non-matching-substring>
      </xsl:analyze-string>
    </xsl:variable>
    <xsl:sequence select="string-join($parts, '')"/>
  </xsl:function>
  <xsl:function name="m:issue" as="element(issue)">
    <xsl:param name="id" as="xs:string"/>
    <xsl:param name="row" as="xs:integer?"/>
    <xsl:param name="key" as="xs:string"/>
    <xsl:param name="table" as="element(csv:table)?"/>
    <xsl:param name="values" as="map(*)"/>
    <xsl:variable name="message" select="$m:messages/message[@key = $id]"/>
    <issue id="{$id}" severity="{$message/@severity}" concept="{$message/@concept}" layer="{$message/@layer}">
      <xsl:if test="exists($row)">
        <xsl:attribute name="row" select="$row"/>
      </xsl:if>
      <xsl:if test="$key != ''">
        <xsl:attribute name="field" select="$key"/>
        <xsl:attribute name="label" select="m:field-label($key, $table)"/>
        <xsl:variable name="column" select="index-of(m:csv-headers($table), $key)[1]"/>
        <xsl:if test="exists($column)">
          <xsl:attribute name="column" select="$column"/>
        </xsl:if>
      </xsl:if>
      <found>
        <xsl:value-of select="m:message-text(string($message/found), $values)"/>
      </found>
      <action>
        <xsl:value-of select="m:message-text(string($message/action), $values)"/>
      </action>
      <xsl:if test="exists($values?choices)"><choices><xsl:sequence select="$values?choices"/></choices></xsl:if>
      <xsl:if test="$id = 'fixed'">
        <before>
          <xsl:value-of select="$values?before"/>
        </before>
        <after>
          <xsl:value-of select="$values?after"/>
        </after>
      </xsl:if>
    </issue>
  </xsl:function>
  <xsl:function name="m:node-key" as="xs:string">
    <xsl:param name="node" as="element()"/>
    <xsl:param name="key" as="xs:string"/>
    <xsl:sequence select="if ($node/ancestor-or-self::car:component) then $key else if ($key='title') then 'collection_name' else 'col_' || $key"/>
  </xsl:function>
  <xsl:function name="m:node-row" as="xs:integer?">
    <xsl:param name="node" as="element()"/>
    <xsl:param name="key" as="xs:string"/>
    <xsl:param name="table" as="element(csv:table)?"/>
    <xsl:variable name="collection" select="empty($node/ancestor-or-self::car:component)"/>
    <xsl:variable name="headers" select="m:csv-headers($table)"/>
    <xsl:variable name="source" select="if ($collection and exists($table))
        then $table/csv:record[position() gt 2][string(csv:field[index-of($headers,$key)[1]]) != ''][1]/@number
        else ($node/ancestor-or-self::*[@source-row][1]/@source-row)[1]"/>
    <xsl:sequence select="if ($source castable as xs:integer) then xs:integer($source) else if ($collection and exists($table)) then 3 else ()"/>
  </xsl:function>
  <xsl:function name="m:invalid-date-part" as="xs:string?">
    <xsl:param name="year" as="xs:string"/><xsl:param name="month" as="xs:string"/><xsl:param name="day" as="xs:string"/>
    <xsl:choose>
      <xsl:when test="$year='' and $month='' and $day=''"/>
      <xsl:when test="not(matches($year,'^[0-9]{4}$'))"><xsl:sequence select="'year'"/></xsl:when>
      <xsl:when test="($day!='' and $month='') or ($month!='' and not(matches($month,'^(0?[1-9]|1[0-2])$')))"><xsl:sequence select="'month'"/></xsl:when>
      <xsl:when test="$day!='' and (not(matches($day,'^[0-9]{1,2}$')) or not(string-join(($year,
        format-integer(xs:integer($month),'00'), format-integer(xs:integer($day),'00')),'-') castable as xs:date))"><xsl:sequence select="'day'"/></xsl:when>
    </xsl:choose>
  </xsl:function>
  <xsl:function name="m:valid-date-endpoint" as="xs:boolean">
    <xsl:param name="value" as="xs:string"/>
    <xsl:variable name="parts" select="tokenize($value, '-')"/>
    <xsl:sequence select="matches($value, '^[0-9]{4}(-[0-9]{2})?(-[0-9]{2})?$') and
        string-join(($parts, '01', '01')[position() le 3], '-') castable as xs:date"/>
  </xsl:function>
  <xsl:function name="m:date-bound" as="xs:string">
    <xsl:param name="value" as="xs:string"/>
    <xsl:param name="upper" as="xs:boolean"/>
    <xsl:variable name="parts" select="tokenize($value, '-')"/>
    <xsl:sequence select="string-join(($parts[1], ($parts[2], if ($upper) then '12' else '01')[1],       ($parts[3], if ($upper) then '31' else '01')[1]), '-')"/>
  </xsl:function>
  <xsl:function name="m:rooted-container" as="xs:boolean">
    <xsl:param name="c" as="element(car:container)?"/><xsl:param name="seen" as="element()*"/>
    <xsl:sequence select="if (empty($c) or exists($c intersect $seen)) then false() else if ($c/@kind='top') then true()
      else m:rooted-container(m:container-parent($c),($seen,$c))"/>
  </xsl:function>
  <xsl:function name="m:canonical-issues" as="element(issue)*">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:param name="table" as="element(csv:table)?"/>
    <xsl:for-each select="$record/car:resource | $record//car:component">
      <xsl:variable name="title-key" select="m:node-key(., 'title')"/>
      <xsl:if test="self::car:component and (normalize-space(@level) = '' or (@level = 'otherlevel' and normalize-space(@otherlevel) = ''))">
        <xsl:sequence select="m:issue('level-missing', m:node-row(., 'level', $table), 'level', $table, map{})"/>
      </xsl:if>
      <xsl:if test="self::car:component and normalize-space(car:title) = '' and empty(car:date[normalize-space(car:display) != '' or normalize-space(@normal) != ''])">
        <xsl:sequence select="m:issue('component-description', m:node-row(., $title-key, $table), $title-key, $table, map{})"/>
      </xsl:if>
      <xsl:for-each select="car:date">
        <xsl:if test="@normal">
          <xsl:variable name="parts" select="tokenize(string(@normal), '/')"/>
          <xsl:variable name="valid" select="count($parts) le 2 and (every $part in $parts satisfies m:valid-date-endpoint($part))"/>
          <xsl:variable name="date-key" select="m:node-key(., 'year_begin')"/>
          <xsl:choose>
            <xsl:when test="not($valid)">
              <xsl:sequence select="m:issue('date-invalid', m:node-row(., $date-key, $table), $date-key, $table, map{'value':string(@normal)})"/>
            </xsl:when>
            <xsl:when test="count($parts) = 2 and m:date-bound($parts[1], false()) gt m:date-bound($parts[2], true())">
              <xsl:sequence select="m:issue('date-reversed', m:node-row(., $date-key, $table), $date-key, $table, map{})"/>
            </xsl:when>
          </xsl:choose>
        </xsl:if>
      </xsl:for-each>
      <xsl:for-each select="car:container[@kind = 'child'][not(@type='item_barcode')]">
        <xsl:if test="not(m:rooted-container(.,()))">
          <xsl:variable name="key" select="m:node-key(., 'child_ind')"/>
          <xsl:sequence select="m:issue('container-parent', m:node-row(., $key, $table), $key, $table, map{})"/>
        </xsl:if>
      </xsl:for-each>
      <xsl:for-each select="car:container[normalize-space(@type) = '' or normalize-space(.) = '']">
        <xsl:variable name="key" select="if (@kind = 'top') then 'top_ind' else 'child_ind'"/>
        <xsl:sequence select="m:issue('container-description', m:node-row(., $key, $table), $key, $table, map{})"/>
      </xsl:for-each>
      <xsl:for-each select="car:container[not(@type = 'item_barcode')][not(m:usual-container(string(.)))]">
        <xsl:variable name="key" select="if (@kind = 'top') then 'top_ind' else 'child_ind'"/>
        <xsl:sequence select="m:issue('container-unusual', m:node-row(., $key, $table), $key, $table, map{'value':string(.)})"/>
      </xsl:for-each>
      <xsl:if test="self::car:component and parent::car:component">
        <xsl:variable name="rank" select="$m:levels(string((@otherlevel,@level)[1]))?rank"/>
        <xsl:variable name="parent-rank" select="$m:levels(string((../@otherlevel,../@level)[1]))?rank"/>
        <xsl:if test="exists($rank) and exists($parent-rank) and $rank lt $parent-rank">
          <xsl:sequence select="m:issue('hierarchy-unusual', m:node-row(., 'level', $table), 'level', $table, map{})"/>
        </xsl:if>
      </xsl:if>
    </xsl:for-each>
  </xsl:function>
  <xsl:template name="m:make-report">
    <xsl:param name="source" as="xs:string"/>
    <xsl:param name="format" as="xs:string"/>
    <xsl:param name="issues" as="element(issue)*"/>
    <xsl:param name="canonical-checked" as="xs:boolean"/>
    <xsl:param name="entry-checked" as="xs:boolean" select="true()"/>
    <xsl:param name="projection-checked" as="xs:boolean" select="false()"/>
    <xsl:param name="components" as="xs:integer" select="0"/>
    <xsl:param name="format-checks" as="element(check)*" select="()"/>
    <xsl:param name="diagnostics" as="element(diagnostic)*" select="()"/>
    <validation-report source="{$source}" format="{$format}" status="{if ($issues[@severity = 'error']) then 'fail' else if ($issues[@severity = 'warning']) then 'warn' else 'pass'}" errors="{count($issues[@severity = 'error'])}" warnings="{count($issues[@severity = 'warning'])}" info="0" fixed="{count($issues[@severity = 'fixed'])}" components="{$components}" entry-checked="{$entry-checked}" canonical-checked="{$canonical-checked}">
      <coverage>
        <xsl:for-each select="$m:messages/check">
          <xsl:variable name="concept" select="string(@concept)"/>
          <xsl:variable name="layer" select="string(@layer)"/>
          <xsl:variable name="matching" select="$issues[@concept = $concept][@layer = $layer]"/>
          <xsl:variable name="state" select="
        if ($matching[@severity = 'error']) then 'blocked'
        else if ($issues[@concept = 'file'][@severity = 'error']) then 'not-run'
        else if ($format != 'yale-custom-csv' and $layer = 'entry') then 'not-applicable'
        else if ($layer = 'entry' and not($entry-checked) and not($concept = ('csv-structure', 'field-codes'))) then 'not-run'
        else if ($layer = 'canonical' and not($canonical-checked)) then 'not-run'
        else if ($layer = 'output' and not($projection-checked)) then 'not-run'
        else if ($matching[@severity = 'warning']) then 'reported' else 'passed'"/>
          <check concept="{$concept}" layer="{$layer}" status="{$state}"/>
        </xsl:for-each>
        <check concept="authority-control" layer="external" status="not-checked"/>
        <check concept="identifier-uniqueness" layer="external" status="not-checked"/>
        <check concept="live-vocabularies" layer="external" status="not-checked"/>
        <xsl:sequence select="$format-checks"/>
      </coverage>
      <xsl:sequence select="$issues"/>
      <xsl:sequence select="$diagnostics"/>
    </validation-report>
  </xsl:template>
</xsl:stylesheet>
