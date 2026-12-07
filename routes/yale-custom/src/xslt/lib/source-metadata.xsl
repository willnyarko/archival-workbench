<?xml version="1.0" encoding="UTF-8"?>
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array" xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local" exclude-result-prefixes="#all">

  <!-- Only these three columns contain generated lists. An empty sequence means invalid;
       an empty array is a valid list with no entries. -->
  <xsl:variable name="m:name-types" select="map{'person':'persname','corporate':'corpname','family':'famname'}"/>
  <xsl:variable name="m:point-types" select="($m:name-types?*, 'subject','geogname','genreform','occupation')"/>
  <xsl:variable name="m:container-attributes" select="('source-id','source-parent','barcode','containerid','encodinganalog','label','altrender','location')"/>
  <xsl:function name="m:valid-detail" as="xs:boolean">
    <xsl:param name="code" as="xs:string"/><xsl:param name="item" as="item()?"/>
    <xsl:choose>
      <xsl:when test="not($item instance of map(*))"><xsl:sequence select="false()"/></xsl:when>
      <xsl:when test="$code = 'container_details'">
        <xsl:sequence select="(every $k in map:keys($item) satisfies
          $k = ('primary','kind','type','indicator',$m:container-attributes) and $item($k) instance of xs:string)
          and not(($item?kind='top' or $item?primary='top') and normalize-space($item?source-parent))
          and (if ($item?primary = ('top','child')) then empty(($item?kind,$item?type,$item?indicator))
            else not(map:contains($item,'primary')) and $item?kind = ('top','child') and normalize-space($item?type) != '' and normalize-space($item?indicator) != '')"/>
      </xsl:when>
      <xsl:otherwise>
        <xsl:variable name="parts" select="$item?parts"/>
        <xsl:sequence select="(every $k in map:keys($item)[. != 'parts'] satisfies
          $k = ('scope','type','name','kind','role','source','identifier') and $item($k) instance of xs:string)
          and $item?scope = ('collection','component') and $item?type =
            (map:keys($m:name-types), if ($code = 'creators') then $m:name-types?* else $m:point-types)
          and (empty($parts) or ($parts instance of array(*) and (every $i in 1 to array:size($parts) satisfies
            let $p := $parts($i) return $p instance of map(*) and (every $k in map:keys($p) satisfies $k=('type','value')) and $p?type instance of xs:string
              and $p?value instance of xs:string and normalize-space($p?value) != '')))
          and (normalize-space($item?name) != '' or exists($parts?*))"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>
  <xsl:function name="m:decode-list" as="array(*)?">
    <xsl:param name="code" as="xs:string"/><xsl:param name="text" as="xs:string"/>
    <xsl:try>
      <xsl:variable name="a" select="parse-json($text,map{'duplicates':'reject'})"/>
      <xsl:if test="$a instance of array(*) and (every $i in 1 to array:size($a) satisfies m:valid-detail($code,$a($i)))
        and ($code != 'container_details' or (every $role in ('top','child') satisfies count($a?*[?primary=$role]) le 1))">
        <xsl:sequence select="$a"/>
      </xsl:if>
      <xsl:catch/>
    </xsl:try>
  </xsl:function>

  <xsl:function name="m:points" as="element()*">
    <xsl:param name="items" as="map(*)*"/><xsl:param name="creator" as="xs:boolean"/>
    <xsl:for-each select="$items">
      <xsl:variable name="p" select="."/>
      <xsl:variable name="type" select="($m:name-types(?type),?type)[1]"/>
      <xsl:element name="car:{if ($creator) then 'origination' else $type}">
        <xsl:if test="$creator">
          <xsl:attribute name="kind" select="(?kind[. != ''],'creator')[1]"/>
          <xsl:attribute name="name-type" select="map:keys($m:name-types)[$m:name-types(.)=$type]"/>
        </xsl:if>
        <xsl:for-each select="('source','identifier','role')[$p(.) != '']">
          <xsl:attribute name="{map{'source':'authority','identifier':'authfilenumber','role':'role'}(.)}" select="$p(.)"/>
        </xsl:for-each>
        <xsl:choose>
          <xsl:when test="exists(?parts?*)"><xsl:for-each select="?parts?*">
            <xsl:if test="position() gt 1"><xsl:text> </xsl:text></xsl:if><car:part type="{?type}"><xsl:value-of select="?value"/></car:part>
          </xsl:for-each></xsl:when>
          <xsl:otherwise><xsl:value-of select="?name"/></xsl:otherwise>
        </xsl:choose>
      </xsl:element>
    </xsl:for-each>
  </xsl:function>
  <xsl:function name="m:point-list" as="xs:string">
    <xsl:param name="component" as="element()*"/><xsl:param name="collection" as="element()*"/>
    <xsl:variable name="items" select="for $p in ($collection,$component) return map:merge((map{
      'scope':if ($p/ancestor::car:component) then 'component' else 'collection',
      'type':if ($p/self::car:origination) then string($p/@name-type) else local-name($p)},
      if ($p/car:part) then map{'parts':array{for $part in $p/car:part return map{'type':string($part/@type),'value':string($part)}}}
      else map{'name':normalize-space($p)}, $p/@*[local-name()=('kind','role','authority','authfilenumber')][.!='']
        ! map:entry((map{'authority':'source','authfilenumber':'identifier'}(local-name()),local-name())[1],string(.))))"/>
    <xsl:sequence select="if (exists($items)) then serialize(array{$items},map{'method':'json'}) else ''"/>
  </xsl:function>
  <xsl:function name="m:container-list" as="xs:string">
    <xsl:param name="node" as="element()"/><xsl:param name="top" as="element()?"/><xsl:param name="child" as="element()?"/>
    <xsl:variable name="items" select="for $c in $node/car:container return
      let $role := if ($c is $top) then 'top' else if ($c is $child) then 'child' else '' return map:merge((
        if ($role != '') then map{'primary':$role} else map{'kind':string($c/@kind),'type':string($c/@type),'indicator':string($c)},
        $c/@*[local-name()=$m:container-attributes][not($role != '' and local-name()=('barcode','containerid','location'))]
          ! map:entry(local-name(),string(.))))"/>
    <xsl:sequence select="if (exists($items)) then serialize(array{$items},map{'method':'json'}) else ''"/>
  </xsl:function>
  <xsl:function name="m:container-parent" as="element(car:container)?">
    <xsl:param name="c" as="element(car:container)"/>
    <xsl:variable name="siblings" select="$c/../car:container[not(@type='item_barcode')]"/>
    <xsl:variable name="matches" select="if ($c/@source-parent) then $siblings[@source-id=$c/@source-parent] else $siblings[@kind='top']"/>
    <xsl:sequence select="if (count($matches)=1) then $matches else ()"/>
  </xsl:function>
</xsl:stylesheet>
