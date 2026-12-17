<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map" xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local" exclude-result-prefixes="#all">
  <xsl:include href="../lib/csv.xsl"/>
  <xsl:include href="../lib/yale-csv-contract.xsl"/>
  <xsl:include href="../lib/ead-full-fields.xsl"/>
  <xsl:output method="text" encoding="UTF-8"/>
  <xsl:function name="m:csv-line" as="xs:string">
    <xsl:param name="cells" as="xs:string*"/>
    <xsl:sequence select="string-join($cells ! m:csv-escape(.),',') || '&#10;'"/>
  </xsl:function>
  <xsl:function name="m:csv-title" as="xs:string">
    <xsl:param name="title" as="element()?"/>
    <xsl:sequence select="m:trim(string-join($title/node() ! (if (self::car:inline[@type='title'][not(*)][not(matches(.,'[&lt;&gt;]'))])
      then '&lt;title&gt;' || . || '&lt;/title&gt;' else string(.))))"/>
  </xsl:function>
  <xsl:function name="m:date-values" as="map(*)">
    <xsl:param name="date" as="element()?"/><xsl:param name="prefix" as="xs:string"/>
    <xsl:variable name="ends" select="tokenize(string($date/@normal),'/')"/>
    <xsl:sequence select="map:merge((map:entry($prefix || 'date_expr',$date/car:display),
      map:entry($prefix || 'date_type', $date/@type[. = 'bulk']),
      for $i in 1 to count($ends) return let $parts := tokenize($ends[$i],'-') return
      for $j in 1 to count($parts) return map:entry($prefix || ('year','month','day')[$j] || ('_begin','_end')[$i],$parts[$j])))"/>
  </xsl:function>
  <xsl:function name="m:description-values" as="map(*)">
    <xsl:param name="node" as="element()"/><xsl:param name="prefix" as="xs:string"/>
    <xsl:variable name="scope" select="if ($prefix) then 'collection' else 'component'"/>
    <xsl:variable name="extent" select="$node/car:extent[car:quantity][1]"/>
    <xsl:sequence select="map:merge((m:date-values($node/car:date[1],$prefix),
      map:entry($prefix || 'extent_no',$extent/car:quantity),map:entry($prefix || 'extent_unit',$extent/car:unit),
      map:entry($prefix || 'language',$node/car:language[1]/@code),for $f in $m:fields[@scope=$scope][@note] return
      map:entry(string($f/@code),string-join($node/car:note[@type=$f/@note]/car:p ! m:trim(string(.)),'&#10;&#10;'))))"/>
  </xsl:function>
  <xsl:function name="m:flat-container" as="map(*)">
    <xsl:param name="role" as="xs:string"/><xsl:param name="c" as="element(car:container)?"/>
    <xsl:sequence select="map:merge((map:entry($role || '_ind',$c),map:entry($role || '_type',$c/@type),
      map:entry($role || '_barcode',m:ead-container-barcode($c)),map:entry($role || '_location',$c/@location)))"/>
  </xsl:function>
  <xsl:function name="m:flat-row" as="xs:string">
    <xsl:param name="maps" as="map(*)+"/>
    <xsl:variable name="row" select="map:merge($maps,map{'duplicates':'use-last'})"/>
    <xsl:sequence select="m:csv-line($m:yale-csv-full-headers ! string($row(.)))"/>
  </xsl:function>
  <xsl:template name="m:canonical-to-yale-csv">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:param name="ead-source" as="element()?" select="()" tunnel="yes"/>
    <xsl:variable name="r" select="$record/car:resource"/>
    <xsl:variable name="source-components" select="array{$ead-source//*[m:ead-is-component(.)]}"/>
    <xsl:variable name="details" select="m:ead-full-values($r,$ead-source/*:archdesc,$ead-source)"/>
    <xsl:variable name="collection" select="map:merge((m:description-values($r,'col_'),$details,map{
      'collection_name':m:csv-title($r/car:title[1]),'call_number':$r/car:identifier[@kind='local'][1],
      'repository':$r/car:repository,'repo_code':$r/car:repository/@code,'repo_country':$r/car:repository/@country,
      'bib_id':$r/car:finding-aid/@bib-id,'fa_url':$r/car:finding-aid/@url,'ead_id':$r/car:finding-aid/@ead-id,
      'fa_script':$r/car:finding-aid/@script,'fa_language':$r/car:finding-aid/@language,
      'col_container_summary':$r/car:extent[@kind='carrier'][1]/car:display,
      'collection_details':string-join((for $k in ('source_uri','other_dates','other_extents','materials_languages','digital_objects','other_notes','other_links')
        return if ($details($k)) then $m:catalog($k)/@label || ' — ' || $details($k) else (),
        $r/car:extent[not(car:quantity)][not(@kind='carrier')]/car:display),'&#10;')}),map{'duplicates':'use-last'})"/>
    <xsl:value-of select="m:csv-line($m:yale-csv-full-headers) || m:csv-line($m:fields/@label/string())"/>
    <xsl:for-each select="($r[not(car:component)],$r//car:component)">
      <xsl:variable name="c" select="self::car:component"/>
      <xsl:variable name="include" select="position()=1"/>
      <xsl:variable name="containers" select="car:container[not(@type='item_barcode')]"/>
      <xsl:variable name="top" select="$containers[@kind='top'][1]"/>
      <xsl:variable name="child" select="$containers[@kind='child'][m:container-parent(.) is $top][1]"/>
      <xsl:variable name="unitid" select="car:identifier[@kind='unitid'][1]"/>
      <xsl:value-of select="m:flat-row((if ($include) then $collection else (),if ($c) then (
        m:description-values($c,''), m:flat-container('top',$top), m:flat-container('child',$child),
        map:remove(m:ead-full-values($c,if ($ead-source) then $source-components(xs:integer(@source-row)) else (),()),('repository','ead_id','fa_title','fa_author','fa_status','fa_language_script')),
        map{'depth':count(ancestor::car:component)+1,'level':(@otherlevel,@level)[1],'title':m:csv-title(car:title[1]),
          'series_no':$unitid[../@level='series'][matches(.,'^[0-9]+$')],'source_unitid':$unitid,
          'physdesc':string-join(car:extent[not(car:quantity)][not(@kind='carrier')]/car:display,'&#10;&#10;'),
          'container_details':m:container-list($c,$top,$child)}) else (),map{
          'creators':m:point-list($c/car:origination,$r[$include]/car:origination),
          'access_points':m:point-list($c/car:controlaccess/*,$r[$include]/car:controlaccess/*)}))"/>
      <xsl:for-each select="$c/car:date[position() gt 1]"><xsl:value-of select="m:flat-row((map{'depth':'0'},m:date-values(.,'')))"/></xsl:for-each>
    </xsl:for-each>
  </xsl:template>
</xsl:stylesheet>
