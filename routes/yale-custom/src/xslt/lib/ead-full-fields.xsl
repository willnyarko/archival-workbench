<?xml version="1.0" encoding="UTF-8"?>
<!-- Source EAD details for the complete CSV view. These values are display text, not import fields. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs car m">

  <xsl:function name="m:ead-detail" as="xs:string?">
    <xsl:param name="label" as="xs:string"/>
    <xsl:param name="value" as="item()*"/>
    <xsl:variable name="clean" select="normalize-space(string-join($value ! string(.), ' '))"/>
    <xsl:sequence select="if ($clean = '') then () else concat($label, ': ', $clean)"/>
  </xsl:function>

  <xsl:function name="m:ead-numbered-lines" as="xs:string">
    <xsl:param name="items" as="xs:string*"/>
    <xsl:sequence select="string-join(for $i in 1 to count($items)
      return concat($i, '. ', $items[$i]), '&#10;')"/>
  </xsl:function>

  <xsl:function name="m:ead-link-description" as="xs:string">
    <xsl:param name="link" as="element()"/>
    <xsl:param name="group" as="element()?"/>
    <xsl:sequence select="string-join((
      m:ead-detail('group title', $group/@title),
      m:ead-detail('group identifier', $group/@identifier),
      m:ead-detail('group description', $group/*[local-name() = ('daodesc', 'descriptivenote')][1]),
      m:ead-detail('link title', $link/@*[local-name() = ('title', 'linktitle')][1]),
      m:ead-detail('description', $link/*[local-name() = ('descriptivenote', 'daodesc')][1]),
      m:ead-detail('identifier', ($link/@identifier, $group/@identifier)[1]),
      m:ead-detail('source uri', ($link/@altrender, $group/@altrender)[1]),
      m:ead-detail('url', $link/@*:href[1]),
      m:ead-detail('role', $link/@*[local-name() = ('role', 'linkrole')][1]),
      m:ead-detail('audience', ($link/@audience, $group/@audience)[1]),
      m:ead-detail('show', $link/@show),
      m:ead-detail('actuate', $link/@actuate)
    ), '; ')"/>
  </xsl:function>

  <xsl:function name="m:ead-digital-lines" as="xs:string*">
    <xsl:param name="did" as="element()?"/>
    <xsl:for-each select="$did/*[local-name() = ('dao', 'daogrp', 'daoset')]">
      <xsl:choose>
        <xsl:when test="local-name() = ('daogrp', 'daoset')">
          <xsl:variable name="group" select="."/>
          <xsl:for-each select="*[local-name() = ('dao', 'daoloc')]">
            <xsl:sequence select="m:ead-link-description(., $group)"/>
          </xsl:for-each>
        </xsl:when>
        <xsl:otherwise>
          <xsl:sequence select="m:ead-link-description(., ())"/>
        </xsl:otherwise>
      </xsl:choose>
    </xsl:for-each>
  </xsl:function>

  <xsl:function name="m:ead-full-values" as="map(*)">
    <xsl:param name="node" as="element()"/><xsl:param name="record" as="element()?"/><xsl:param name="ead-root" as="element()?"/>
    <xsl:variable name="did" select="$record/*:did[1]" as="element()?"/>
    <xsl:variable name="collection" select="exists($node/self::car:resource)" as="xs:boolean"/>
    <xsl:variable name="header" select="$ead-root/*[local-name() = ('eadheader', 'control')][1]" as="element()?"/>
    <xsl:variable name="ead-id" select="($header/*[local-name() = ('eadid', 'recordid')])[1]" as="element()?"/>
    <xsl:variable name="titleproper" select="($header/*:filedesc/*:titlestmt/*:titleproper[not(@type = 'filing' or @localtype = 'filing')],
      $header/*:filedesc/*:titlestmt/*:titleproper)[1]" as="element()?"/>
    <xsl:variable name="finding-language" select="($header//*:langusage/*:language,
      $header//*:languagedeclaration/*:language)[1]" as="element()?"/>
    <xsl:variable name="finding-script" select="($finding-language/@scriptcode,
      $header//*:languagedeclaration/*:script/@scriptcode)[1]"/>
    <xsl:variable name="dates" select="$did/*[local-name() = ('unitdate', 'unitdatestructured')]
      [position() gt 1 or @type[. != 'inclusive'] or @unitdatetype[. != 'inclusive']]" as="element()*"/>
    <xsl:variable name="extents" select="$node/car:extent[position() gt 1]" as="element(car:extent)*"/>
    <xsl:variable name="languages" select="$did/*:langmaterial/descendant::node()[
      self::*[local-name() = ('language', 'script', 'descriptivenote')] or
      self::text()[parent::*:langmaterial]
      [normalize-space(.) != '']]" as="node()*"/>
    <xsl:variable name="other-notes" select="($record/*, $did/*)
      [local-name() = ('bibliography', 'fileplan', 'index', 'legalstatus', 'materialspec', 'note', 'odd') or (local-name()='abstract' and not($collection))]" as="element()*"/>
    <!-- The dsc preamble belongs to the collection; nested components write their own rows. -->
    <xsl:variable name="other-links" select="$record/*
      [not(local-name() = 'dsc' or local-name() = 'c' or matches(local-name(), '^c[0-9]+$'))]
      /descendant-or-self::*[local-name() = ('ref', 'extref', 'ptr', 'extptr')]
      | $record/*:dsc/*
      [not(local-name() = 'c' or matches(local-name(), '^c[0-9]+$'))]
      /descendant-or-self::*[local-name() = ('ref', 'extref', 'ptr', 'extptr')]" as="element()*"/>
    <xsl:sequence select="map{
      'repository':if ($collection) then normalize-space(string(($did/*:repository, $header//*:publisher)[1])) else '',
      'ead_id':if ($collection) then normalize-space(string($ead-id)) else '',
      'fa_title':if ($collection) then normalize-space(string($titleproper)) else '',
      'fa_author':if ($collection) then normalize-space(string($header//*:titlestmt/*:author[1])) else '',
      'fa_language_script':if ($collection) then normalize-space(string-join(($finding-language/@langcode, $finding-script) ! string(.), ' / ')) else '',
      'fa_status':if ($collection) then normalize-space(string(($header/@findaidstatus,
        $header/*:localcontrol[@localtype = 'findaidstatus']/*:term)[1])) else '',
      'source_uri':normalize-space(string($record/@altrender)),
      'source_component_id':if ($collection) then '' else normalize-space(string($record/@id)),
      'other_dates':m:ead-numbered-lines(for $date in $dates return string-join((
        m:ead-detail('type', ($date/@type, $date/@unitdatetype)[1]),
        m:ead-detail('date', m:ead-date-display($date)),
        m:ead-detail('normal', m:ead-date-normal($date)), m:ead-detail('label', $date/@label), m:ead-detail('certainty', $date/@certainty), m:ead-detail('calendar', $date/@calendar), m:ead-detail('era', $date/@era)
      ), '; ')),
      'other_extents':m:ead-numbered-lines(for $extent in $extents return string-join((
        m:ead-detail('kind', $extent/@kind),
        m:ead-detail('extent', if ($extent/car:display) then $extent/car:display
          else ($extent/car:quantity, $extent/car:unit))
      ), '; ')),
      'materials_languages':m:ead-numbered-lines(for $language in $languages return string-join((
        m:ead-detail('kind', if ($language/self::text()) then 'prose' else local-name($language)),
        m:ead-detail('language code', $language/@langcode),
        m:ead-detail('script code', $language/@scriptcode),
        m:ead-detail('text', $language)
      ), '; ')),
      'digital_objects':m:ead-numbered-lines(m:ead-digital-lines($did)),
      'other_notes':m:ead-numbered-lines(for $note in $other-notes return string-join((
        m:ead-detail('kind', local-name($note)), m:ead-detail('text', $note)
      ), '; ')),
      'other_links':m:ead-numbered-lines(for $link in $other-links return string-join((
        m:ead-detail('text', $link), m:ead-detail('url', $link/@*:href[1])
      ), '; '))}"/>
  </xsl:function>
</xsl:stylesheet>
