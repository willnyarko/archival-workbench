<?xml version="1.0" encoding="UTF-8"?>
<!-- Read EAD into a canonical record. Shared mappings handle the EAD2002 and
     EAD3 structures currently supported by the route. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs car m">

  <xsl:include href="../lib/source-kind.xsl"/>

  <xsl:variable name="m:ead-note-names" as="xs:string*" select="(
    'bioghist', 'scopecontent', 'arrangement', 'accessrestrict',
    'userestrict', 'acqinfo', 'processinfo', 'prefercite', 'phystech',
    'odd', 'custodhist', 'appraisal', 'accruals', 'originalsloc',
    'altformavail', 'relatedmaterial', 'separatedmaterial', 'otherfindaid'
  )"/>

  <xsl:function name="m:ead-first-text" as="xs:string">
    <xsl:param name="nodes" as="node()*"/>
    <xsl:sequence select="normalize-space(string(($nodes[normalize-space(string(.)) != ''])[1]))"/>
  </xsl:function>

  <xsl:function name="m:ead-date-part" as="xs:string">
    <xsl:param name="part" as="element()?"/>
    <xsl:sequence select="normalize-space(string(($part[normalize-space(string(.)) != ''], $part/@standarddate)[1]))"/>
  </xsl:function>

  <!-- Find a Resource URI in common EAD export locations. ArchivesSpace
       uses archdesc/@altrender; the other candidates are accepted only when they
       contain a repository Resource path. -->
  <xsl:function name="m:ead-aspace-resource-uri" as="xs:string">
    <xsl:param name="candidates" as="item()*"/>
    <xsl:variable name="pattern" as="xs:string" select="'/repositories/[0-9]+/resources/[0-9]+'"/>
    <xsl:variable name="found" as="xs:string*">
      <xsl:for-each select="$candidates">
        <xsl:variable name="value" as="xs:string" select="normalize-space(string(.))"/>
        <xsl:if test="matches($value, $pattern)">
          <xsl:sequence select="replace($value, concat('^.*?(', $pattern, ').*$'), '$1')"/>
        </xsl:if>
      </xsl:for-each>
    </xsl:variable>
    <xsl:sequence select="($found, '')[1]"/>
  </xsl:function>

  <xsl:function name="m:ead-date-display" as="xs:string">
    <xsl:param name="date" as="element()?"/>
    <xsl:choose>
      <xsl:when test="empty($date)">
        <xsl:sequence select="''"/>
      </xsl:when>
      <xsl:when test="local-name($date) = 'unitdatestructured' and normalize-space(string($date/@altrender)) != ''">
        <xsl:sequence select="normalize-space(string($date/@altrender))"/>
      </xsl:when>
      <xsl:when test="$date/*:datesingle">
        <xsl:sequence select="m:ead-date-part($date/*:datesingle[1])"/>
      </xsl:when>
      <xsl:when test="$date/*:daterange">
        <xsl:variable name="range" select="$date/*:daterange[1]" as="element()"/>
        <xsl:sequence select="string-join((m:ead-date-part($range/*:fromdate[1]), m:ead-date-part($range/*:todate[1]))[. != ''], '-')"/>
      </xsl:when>
      <xsl:otherwise>
        <xsl:sequence select="normalize-space(string($date))"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <xsl:function name="m:ead-date-normal" as="xs:string">
    <xsl:param name="date" as="element()?"/>
    <xsl:choose>
      <xsl:when test="empty($date)">
        <xsl:sequence select="''"/>
      </xsl:when>
      <xsl:when test="$date/@normal">
        <xsl:sequence select="normalize-space(string($date/@normal))"/>
      </xsl:when>
      <xsl:when test="$date/*:datesingle/@standarddate">
        <xsl:sequence select="normalize-space(string($date/*:datesingle[1]/@standarddate))"/>
      </xsl:when>
      <xsl:otherwise>
        <xsl:variable name="from" select="normalize-space(string($date//*:fromdate[1]/@standarddate))"/>
        <xsl:variable name="to" select="normalize-space(string($date//*:todate[1]/@standarddate))"/>
        <xsl:sequence select="if ($from != '' and $to != '') then concat($from, '/', $to) else if ($from != '') then $from else $to"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <xsl:function name="m:ead-extent-quantity" as="xs:string">
    <xsl:param name="display" as="xs:string"/>
    <xsl:sequence select="if (matches($display, '^([0-9]+(\.[0-9]+)?)\s+\S')) then
      replace($display, '^([0-9]+(\.[0-9]+)?)\s+(.+)$', '$1') else ''"/>
  </xsl:function>

  <xsl:function name="m:ead-extent-unit" as="xs:string">
    <xsl:param name="display" as="xs:string"/>
    <xsl:variable name="unit" select="if (m:ead-extent-quantity($display) != '')
      then replace($display, '^([0-9]+(\.[0-9]+)?)\s+(.+)$', '$3') else ''"/>
    <xsl:sequence select="if (matches($unit, '^linear\s+feet$', 'i')) then 'linear_feet' else $unit"/>
  </xsl:function>

  <xsl:template name="m:ead-extent-to-canonical">
    <xsl:param name="display" as="xs:string"/>
    <xsl:param name="kind" as="xs:string" select="'spaceoccupied'"/>
    <xsl:param name="quantity" as="xs:string" select="''"/>
    <xsl:param name="unit" as="xs:string" select="''"/>
    <xsl:variable name="value" select="normalize-space($display)" as="xs:string"/>
    <xsl:if test="$value != '' or $quantity != '' or $unit != ''">
      <car:extent kind="{$kind}">
        <xsl:variable name="parsed-quantity" select="if ($quantity != '') then $quantity else m:ead-extent-quantity($value)"/>
        <xsl:variable name="parsed-unit" select="if ($unit != '') then $unit else m:ead-extent-unit($value)"/>
        <xsl:if test="$parsed-quantity != ''"><car:quantity><xsl:value-of select="$parsed-quantity"/></car:quantity></xsl:if>
        <xsl:if test="$parsed-unit != ''"><car:unit><xsl:value-of select="$parsed-unit"/></car:unit></xsl:if>
        <xsl:if test="$value != ''"><car:display><xsl:value-of select="$value"/></car:display></xsl:if>
      </car:extent>
    </xsl:if>
  </xsl:template>

  <xsl:template name="m:ead-physdesc-to-canonical">
    <xsl:param name="physdesc" as="element()"/>
    <xsl:choose>
      <xsl:when test="local-name($physdesc) = 'physdescstructured'">
        <xsl:variable name="quantity" select="m:ead-first-text($physdesc/*:quantity)"/>
        <xsl:variable name="unit" select="m:ead-first-text($physdesc/*:unittype)"/>
        <xsl:call-template name="m:ead-extent-to-canonical">
          <xsl:with-param name="display" select="normalize-space(string-join(($quantity, $unit)[. != ''], ' '))"/>
          <xsl:with-param name="kind" select="if ($physdesc/@coverage = 'other') then 'carrier' else 'spaceoccupied'"/>
          <xsl:with-param name="quantity" select="$quantity"/>
          <xsl:with-param name="unit" select="if (matches($unit, '^linear\s+feet$', 'i')) then 'linear_feet' else $unit"/>
        </xsl:call-template>
      </xsl:when>
      <xsl:when test="$physdesc/*:extent">
        <xsl:for-each select="$physdesc/*:extent">
          <xsl:call-template name="m:ead-extent-to-canonical">
            <xsl:with-param name="display" select="normalize-space(string(.))"/>
            <xsl:with-param name="kind" select="if (@altrender = 'carrier' or @type = 'carrier') then 'carrier' else 'spaceoccupied'"/>
          </xsl:call-template>
        </xsl:for-each>
      </xsl:when>
      <xsl:otherwise>
        <xsl:call-template name="m:ead-extent-to-canonical">
          <xsl:with-param name="display" select="normalize-space(string($physdesc))"/>
          <xsl:with-param name="kind" select="if ($physdesc/@localtype = 'container_summary') then 'carrier' else 'spaceoccupied'"/>
        </xsl:call-template>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:template>

  <xsl:template name="m:ead-languages-to-canonical">
    <xsl:param name="did" as="element()?"/>
    <xsl:for-each select="$did/*:langmaterial">
      <xsl:variable name="languages" select=".//*:language" as="element()*"/>
      <xsl:for-each select="$languages">
        <car:language>
          <xsl:if test="normalize-space(string(@langcode)) != ''"><xsl:attribute name="code" select="normalize-space(string(@langcode))"/></xsl:if>
          <xsl:if test="normalize-space(string(@scriptcode)) != ''"><xsl:attribute name="script" select="normalize-space(string(@scriptcode))"/></xsl:if>
          <xsl:value-of select="normalize-space(string(.))"/>
        </car:language>
      </xsl:for-each>
    </xsl:for-each>
  </xsl:template>

  <xsl:template name="m:ead-langmaterial-notes-to-canonical">
    <xsl:param name="did" as="element()?"/>
    <xsl:for-each select="$did/*:langmaterial">
      <xsl:choose>
        <xsl:when test="*:descriptivenote">
          <xsl:for-each select="*:descriptivenote">
            <xsl:call-template name="m:ead-note-to-canonical">
              <xsl:with-param name="note" select="."/>
              <xsl:with-param name="type" select="'langmaterial'"/>
            </xsl:call-template>
          </xsl:for-each>
        </xsl:when>
        <xsl:when test="not(.//*:language) and normalize-space(string(.)) != ''">
          <xsl:call-template name="m:ead-note-to-canonical">
            <xsl:with-param name="note" select="."/>
            <xsl:with-param name="type" select="'langmaterial'"/>
          </xsl:call-template>
        </xsl:when>
        <xsl:when test="text()[normalize-space(.) != '']">
          <car:note type="langmaterial"><car:p><xsl:value-of select="normalize-space(string-join(text(), ' '))"/></car:p></car:note>
        </xsl:when>
      </xsl:choose>
    </xsl:for-each>
  </xsl:template>

  <xsl:function name="m:ead-is-component" as="xs:boolean">
    <xsl:param name="node" as="node()"/>
    <xsl:sequence select="$node instance of element() and (local-name($node) = 'c' or matches(local-name($node), '^c\d+$'))"/>
  </xsl:function>

  <!-- Parentage follows the source link. A type such as folder does not make
       a container a child, and an unlinked folder can be a top container. -->
  <xsl:function name="m:ead-container-kind" as="xs:string">
    <xsl:param name="container" as="element()"/>
    <xsl:sequence select="if (normalize-space(string($container/@parent)) != '') then 'child' else 'top'"/>
  </xsl:function>

  <!-- Both levels and both EAD encodings use the same name and subject model. -->
  <xsl:function name="m:ead-points" as="element()*">
    <xsl:param name="nodes" as="element()*"/><xsl:param name="creator" as="xs:boolean"/>
    <xsl:for-each select="$nodes[normalize-space()]">
      <xsl:sequence select="m:points(map{
        'type':if (local-name()='name') then 'persname' else local-name(), 'name':normalize-space(.),
        'kind':lower-case(normalize-space(../@label)), 'role':string(@role),
        'source':string(@source),'identifier':string((@identifier,@authfilenumber)[1]),
        'parts':array{for $p in *:part[normalize-space()] return map{'type':string($p/@localtype),'value':normalize-space($p)}}},$creator)"/>
    </xsl:for-each>
  </xsl:function>
  <xsl:function name="m:ead-access" as="element(car:controlaccess)?">
    <xsl:param name="node" as="element()"/>
    <xsl:variable name="points" select="m:ead-points($node/*:controlaccess//*[local-name()=$m:point-types],false())"/>
    <xsl:if test="$points"><car:controlaccess><xsl:sequence select="$points"/></car:controlaccess></xsl:if>
  </xsl:function>
  <xsl:template name="m:ead-to-canonical" as="element(car:record)">
    <xsl:param name="ead-root" as="element()"/>
    <!-- Direct EAD scenarios also pass through this gate. -->
    <xsl:if test="m:kind-of-root($ead-root) = ''">
      <xsl:sequence select="error(QName('urn:yale:bulk-import-workflow:local', 'unsupported-source'))"/>
    </xsl:if>
    <xsl:variable name="archdesc" select="$ead-root/*:archdesc" as="element()?"/>
    <xsl:variable name="did" select="$archdesc/*:did" as="element()?"/>
    <xsl:if test="empty($did)">
      <xsl:sequence select="error(QName('urn:yale:bulk-import-workflow:local', 'missing-collection-description'))"/>
    </xsl:if>
    <xsl:variable name="title" select="($did/*:unittitle[normalize-space(string(.)) != ''], $ead-root/*[local-name() = ('eadheader', 'control')]/*:filedesc/*:titlestmt/*:titleproper[normalize-space(string(.)) != ''])[1]" as="element()?"/>
    <car:record schema-version="1">
      <car:resource>
        <xsl:variable name="identifier" select="m:ead-first-text(($did/*:unitid, $ead-root/*:eadheader/*:eadid, $ead-root/*:control/*:recordid))" as="xs:string"/>
        <xsl:if test="$identifier != ''">
          <car:identifier kind="local" primary="true"><xsl:value-of select="$identifier"/></car:identifier>
        </xsl:if>
        <xsl:variable name="aspace-resource-uri" as="xs:string" select="m:ead-aspace-resource-uri((
          $archdesc/@altrender,
          $ead-root/*:eadheader/*:eadid/@url,
          $ead-root/*:control/*:recordid/@instanceurl))"/>
        <xsl:if test="$aspace-resource-uri != ''">
          <car:identifier kind="aspace-resource-uri"><xsl:value-of select="$aspace-resource-uri"/></car:identifier>
        </xsl:if>
        <xsl:if test="exists($title)">
          <car:title kind="primary"><xsl:apply-templates select="$title/node()" mode="m:ead-inline"/></car:title>
        </xsl:if>
        <xsl:variable name="repository" select="m:ead-first-text(($did/*:repository, $ead-root/*:control/*:maintenanceagency/*:agencyname, $ead-root/*:control/*:filedesc/*:publicationstmt/*:publisher))" as="xs:string"/>
        <xsl:if test="$repository != '' or $ead-root/*/(*:maintenanceagency|*:eadid[@mainagencycode or @countrycode])">
          <car:repository code="{replace(string(($ead-root/*/*:maintenanceagency/*:agencycode,$ead-root/*/*:eadid/@mainagencycode)[1]), '^[A-Z]{2}-', '')}" country="{string(($ead-root/*/*:maintenanceagency/@countrycode,$ead-root/*/*:eadid/@countrycode)[1])}"><xsl:value-of select="$repository"/></car:repository>
        </xsl:if>
        <xsl:sequence select="m:ead-points($did/*:origination/*[local-name()=($m:name-types?*,'name')],true())"/>
        <xsl:for-each select="$did/*[local-name() = ('unitdate', 'unitdatestructured')]">
          <xsl:call-template name="m:ead-date-to-canonical">
            <xsl:with-param name="date" select="."/>
          </xsl:call-template>
        </xsl:for-each>
        <xsl:for-each select="$did/*[local-name() = ('physdesc', 'physdescstructured')]">
          <xsl:call-template name="m:ead-physdesc-to-canonical"><xsl:with-param name="physdesc" select="."/></xsl:call-template>
        </xsl:for-each>
        <xsl:call-template name="m:ead-languages-to-canonical"><xsl:with-param name="did" select="$did"/></xsl:call-template>
        <xsl:variable name="finding-language" select="($ead-root//*:langusage/*:language, $ead-root//*:languagedeclaration/*:language)[1]"/>
        <xsl:variable name="finding-script" select="($finding-language/@scriptcode, $ead-root//*:languagedeclaration/*:script/@scriptcode)[1]"/>
        <xsl:if test="$finding-language/@langcode or $finding-script or $ead-root/*/(*:recordid|*:eadid|*:otherrecordid[@localtype='BIB'])"><car:finding-aid ead-id="{string(($ead-root//*[local-name() = ('recordid','eadid')])[1])}" url="{string(($ead-root//*:recordid/@instanceurl,$ead-root//*:eadid/@url)[1])}" bib-id="{string(($ead-root//*:otherrecordid[@localtype = 'BIB'])[1])}"><xsl:if test="$finding-language/@langcode"><xsl:attribute name="language" select="$finding-language/@langcode"/></xsl:if><xsl:if test="$finding-script"><xsl:attribute name="script" select="$finding-script"/></xsl:if></car:finding-aid></xsl:if>
        <xsl:for-each select="$did/*[local-name() = ('abstract', 'physloc')]">
          <xsl:call-template name="m:ead-note-to-canonical">
            <xsl:with-param name="note" select="."/>
          </xsl:call-template>
        </xsl:for-each>
        <xsl:call-template name="m:ead-langmaterial-notes-to-canonical"><xsl:with-param name="did" select="$did"/></xsl:call-template>
        <xsl:for-each select="$archdesc/*[local-name() = $m:ead-note-names]">
          <xsl:call-template name="m:ead-note-to-canonical">
            <xsl:with-param name="note" select="."/>
          </xsl:call-template>
        </xsl:for-each>
        <xsl:sequence select="m:ead-access($archdesc)"/>
        <xsl:apply-templates select="$archdesc/*:dsc/*[m:ead-is-component(.)]" mode="m:ead-component-to-canonical"/>
      </car:resource>
    </car:record>
  </xsl:template>

  <xsl:function name="m:ead-container-barcode" as="xs:string">
    <xsl:param name="container" as="element(car:container)?"/>
    <xsl:variable name="attribute" select="string(($container/@barcode, $container/@containerid)[normalize-space(.) != ''][1])"/>
    <xsl:variable name="metadata" select="$container/../car:container[@type = 'item_barcode'][@source-parent = $container/@source-id][1]"/>
    <xsl:variable name="label" select="string($container/@label)"/>
    <xsl:sequence select="if ($attribute != '') then $attribute else if ($metadata) then string($metadata)
      else if (matches($label, '\[([^\[\]]+)\]\s*$')) then replace($label, '^.*\[([^\[\]]+)\]\s*$', '$1') else ''"/>
  </xsl:function>

  <xsl:template name="m:ead-date-to-canonical">
    <xsl:param name="date" as="element()"/>
    <car:date type="{if ($date/@type) then string($date/@type) else if ($date/@unitdatetype) then string($date/@unitdatetype) else 'inclusive'}">
      <xsl:variable name="normal" select="m:ead-date-normal($date)" as="xs:string"/>
      <xsl:if test="$normal != ''">
        <xsl:attribute name="normal" select="$normal"/>
      </xsl:if>
      <car:display><xsl:value-of select="m:ead-date-display($date)"/></car:display>
    </car:date>
  </xsl:template>

  <xsl:template name="m:ead-note-to-canonical">
    <xsl:param name="note" as="element()"/>
    <xsl:param name="type" as="xs:string" select="local-name($note)"/>
    <car:note type="{$type}">
      <xsl:if test="$note/*:head[normalize-space(string(.)) != '']">
        <car:head><xsl:value-of select="normalize-space(string($note/*:head[1]))"/></car:head>
      </xsl:if>
      <xsl:variable name="body" select="m:note-blocks($note/node() except $note/*:head)"/>
      <xsl:sequence select="$body"/><xsl:if test="empty($body)"><car:p/></xsl:if>
    </car:note>
  </xsl:template>

  <xsl:variable name="m:blocks" select="('p','item','defitem','label','list','entry','row','table','blockquote','chronitem','event','head','lb')"/>
  <xsl:function name="m:note-blocks" as="element(car:p)*">
    <xsl:param name="nodes" as="node()*"/>
    <xsl:for-each-group select="$nodes" group-adjacent="if (descendant-or-self::*[local-name()=$m:blocks]) then generate-id(.) else ''">
      <xsl:choose><xsl:when test="current-grouping-key()"><xsl:sequence select="m:note-blocks(node())"/></xsl:when>
        <xsl:when test="current-group()[normalize-space()]"><car:p><xsl:apply-templates select="current-group()" mode="m:ead-inline"/></car:p></xsl:when></xsl:choose>
    </xsl:for-each-group>
  </xsl:function>

  <xsl:template match="text()" mode="m:ead-inline">
    <xsl:value-of select="replace(string(.), '\s+', ' ')"/>
  </xsl:template>

  <xsl:template match="*[local-name() = ('title', 'emph')]" mode="m:ead-inline">
    <car:inline type="{local-name(.)}">
      <xsl:if test="normalize-space(string(@render)) != ''"><xsl:attribute name="render" select="normalize-space(string(@render))"/></xsl:if>
      <xsl:apply-templates select="node()" mode="m:ead-inline"/>
    </car:inline>
  </xsl:template>

  <xsl:template match="*" mode="m:ead-inline">
    <xsl:apply-templates select="node()" mode="m:ead-inline"/>
  </xsl:template>

  <xsl:template match="*" mode="m:ead-component-to-canonical">
    <xsl:variable name="component" select="." as="element()"/>
    <xsl:variable name="did" select="$component/*:did[1]" as="element()?"/>
    <!-- Document-order index links this component to its source EAD element
         when the CSV displays source-only details. -->
    <xsl:variable name="row" as="xs:integer">
      <xsl:number level="any" count="*[m:ead-is-component(.)]"/>
    </xsl:variable>
    <car:component level="{string($component/@level)}" source-row="{$row}">
      <xsl:if test="$component/@otherlevel"><xsl:attribute name="otherlevel" select="$component/@otherlevel"/></xsl:if>
      <xsl:if test="$component/@id">
        <car:identifier kind="component-id"><xsl:value-of select="$component/@id"/></car:identifier>
      </xsl:if>
      <xsl:variable name="unitid" select="m:ead-first-text($did/*:unitid)" as="xs:string"/>
      <xsl:if test="$unitid != ''">
        <car:identifier kind="unitid"><xsl:value-of select="$unitid"/></car:identifier>
      </xsl:if>
      <xsl:variable name="title" select="$did/*:unittitle[normalize-space(string(.)) != ''][1]" as="element()?"/>
      <xsl:if test="exists($title)">
        <car:title kind="primary">
          <xsl:apply-templates select="$title/node()" mode="m:ead-inline"/>
        </car:title>
      </xsl:if>
      <xsl:sequence select="m:ead-points($did/*:origination/*[local-name()=($m:name-types?*,'name')],true())"/>
      <xsl:for-each select="$did/*[local-name() = ('unitdate', 'unitdatestructured')]">
        <xsl:call-template name="m:ead-date-to-canonical">
          <xsl:with-param name="date" select="."/>
        </xsl:call-template>
      </xsl:for-each>
      <xsl:for-each select="$did/*[local-name() = ('physdesc', 'physdescstructured')]">
        <xsl:call-template name="m:ead-physdesc-to-canonical"><xsl:with-param name="physdesc" select="."/></xsl:call-template>
      </xsl:for-each>
      <xsl:for-each select="$did/*:container">
        <car:container kind="{m:ead-container-kind(.)}" type="{string((@type, @localtype)[1])}">
          <xsl:for-each select="@barcode | @containerid | @encodinganalog | @label | @altrender">
            <xsl:attribute name="{local-name(.)}" select="string(.)"/>
          </xsl:for-each>
          <xsl:if test="@id"><xsl:attribute name="source-id" select="@id"/></xsl:if>
          <xsl:if test="@parent"><xsl:attribute name="source-parent" select="@parent"/></xsl:if>
          <xsl:variable name="locations" select="if (@location) then string(@location) else string-join(analyze-string(string(@altrender), '/locations/[0-9]+')/*:match ! string(.), ' ')"/>
          <xsl:if test="$locations != ''"><xsl:attribute name="location" select="$locations"/></xsl:if>
          <xsl:value-of select="normalize-space(string(.))"/>
        </car:container>
      </xsl:for-each>
      <xsl:call-template name="m:ead-languages-to-canonical"><xsl:with-param name="did" select="$did"/></xsl:call-template>
      <xsl:for-each select="$did/*:physloc">
        <xsl:call-template name="m:ead-note-to-canonical"><xsl:with-param name="note" select="."/></xsl:call-template>
      </xsl:for-each>
      <xsl:call-template name="m:ead-langmaterial-notes-to-canonical"><xsl:with-param name="did" select="$did"/></xsl:call-template>
      <xsl:for-each select="$component/*[local-name() = $m:ead-note-names]">
        <xsl:call-template name="m:ead-note-to-canonical">
          <xsl:with-param name="note" select="."/>
        </xsl:call-template>
      </xsl:for-each>
      <xsl:sequence select="m:ead-access($component)"/>
      <xsl:apply-templates select="$component/*[m:ead-is-component(.)]" mode="m:ead-component-to-canonical"/>
    </car:component>
  </xsl:template>
</xsl:stylesheet>
