<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:csv="urn:yale:csv:1" xmlns:car="urn:yale:canonical-archival-record:1" xmlns:m="urn:yale:bulk-import-workflow:local" exclude-result-prefixes="#all">
  <!-- The 3.3.1 importer escapes ampersands in inner_xml. Titles are then
       serialized as XML fragments, including inline title tags and escaped >. -->
  <xsl:function name="m:aspace-limits" as="element(issue)*">
    <xsl:param name="record" as="element(car:record)"/><xsl:param name="table" as="element(csv:table)"/>
    <xsl:for-each select="$record//(car:title|car:date|car:identifier[@kind=('local','unitid')])">
      <xsl:variable name="title" select="exists(self::car:title)"/>
      <xsl:variable name="field" select="if ($title) then m:node-key(.,'title') else if (self::car:date) then m:node-key(.,'date_expr')
        else if (@kind='local') then 'call_number' else 'series_no'"/>
      <xsl:variable name="limit" select="$m:settings?limits(if ($title) then (if (parent::car:resource) then 'collection_title' else 'title')
        else if (self::car:date) then 'date_expression' else if (@kind='local') then 'call_number' else 'component_id')"/>
      <xsl:variable name="value" select="replace(string((car:display,.)[1]),'&amp;','&amp;amp;')"/>
      <xsl:variable name="length" select="if ($title) then string-length(replace($value,'&gt;','&amp;gt;')) + 15 * count(car:inline[@type='title'])
        else string-length($value)"/>
      <xsl:if test="$length gt $limit"><xsl:sequence select="m:issue('value-length',m:node-row(.,$field,$table),$field,$table,map{'maximum':$limit})"/></xsl:if>
    </xsl:for-each>
  </xsl:function>
  <xsl:function name="m:limit-check" as="element(check)">
    <xsl:param name="issues" as="element(issue)*"/>
    <check concept="content" layer="target" status="{if ($issues[@id='value-length']) then 'blocked' else 'passed'}"/>
  </xsl:function>
</xsl:stylesheet>
