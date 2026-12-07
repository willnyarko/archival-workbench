<?xml version='1.0' encoding='UTF-8'?>
<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:car="urn:yale:canonical-archival-record:1" xmlns:m="urn:yale:bulk-import-workflow:local" version="3.0" exclude-result-prefixes="xs car m">
  <xsl:template name="m:render-tree">
    <xsl:param name="record" as="element(car:record)?"/>
    <xsl:param name="report" as="element(validation-report)"/>
    <html lang="en">
      <xsl:call-template name="m:html-head">
        <xsl:with-param name="title" select="m:ui('tree-title')"/>
      </xsl:call-template>
      <body>
        <xsl:call-template name="m:report-header">
          <xsl:with-param name="report" select="$report"/>
          <xsl:with-param name="title" select="m:ui('tree-title')"/>
        </xsl:call-template>
        <xsl:if test="$report/@errors = '0' and exists($record)">
          <section>
            <ul class="tree">
              <xsl:apply-templates select="$record/car:resource" mode="m:tree">
                <xsl:with-param name="format" select="string($report/@format)" tunnel="yes"/>
              </xsl:apply-templates>
            </ul>
          </section>
        </xsl:if>
        <xsl:call-template name="m:report-findings">
          <xsl:with-param name="report" select="$report"/>
        </xsl:call-template>
      </body>
    </html>
  </xsl:template>
  <xsl:template match="car:resource | car:component" mode="m:tree">
    <li>
      <xsl:choose>
        <xsl:when test="car:component">
          <details>
            <xsl:if test="self::car:resource">
              <xsl:attribute name="open">open</xsl:attribute>
            </xsl:if>
            <summary>
              <xsl:call-template name="m:tree-label"/>
            </summary>
            <ul class="tree">
              <xsl:apply-templates select="car:component" mode="m:tree"/>
            </ul>
          </details>
        </xsl:when>
        <xsl:otherwise>
          <div class="leaf">
            <xsl:call-template name="m:tree-label"/>
          </div>
        </xsl:otherwise>
      </xsl:choose>
    </li>
  </xsl:template>
  <xsl:template name="m:tree-label">
    <xsl:param name="format" as="xs:string" tunnel="yes"/>
    <xsl:variable name="type" select="if (self::car:resource) then m:ui('resource') else string(($m:levels(string(@level))?display, @otherlevel, @level)[1])"/>
    <span class="type">
      <xsl:value-of select="$type"/>
    </span>
    <xsl:if test="car:identifier[@kind = ('local', 'unitid')]">
      <span class="identifier">
        <xsl:value-of select="car:identifier[@kind = ('local', 'unitid')][1]"/>
      </span>
    </xsl:if>
    <xsl:choose>
      <xsl:when test="normalize-space(car:title) != ''">
        <span class="title">
          <xsl:apply-templates select="car:title/node()" mode="m:tree-inline"/>
        </span>
        <xsl:if test="car:date">
          <span class="dates">
            <xsl:value-of select="string-join(car:date ! string((car:display[normalize-space(.) != ''], @normal)[1]), ', ')"/>
          </span>
        </xsl:if>
      </xsl:when>
      <xsl:otherwise>
        <span class="title">
          <xsl:value-of select="string-join(car:date ! string((car:display[normalize-space(.) != ''], @normal)[1]), ', ')"/>
        </span>
      </xsl:otherwise>
    </xsl:choose>
    <xsl:if test="car:container[not(@type = 'item_barcode')]">
      <span class="containers">
        <xsl:for-each select="car:container[not(@type = 'item_barcode')]">
          <xsl:if test="position() gt 1">
            <xsl:text> · </xsl:text>
          </xsl:if>
          <xsl:value-of select="string(($m:container-types(string(@type))?display, @type)[1])"/>
          <xsl:text> </xsl:text>
          <xsl:value-of select="."/>
          <xsl:variable name="barcode" select="m:ead-container-barcode(.)"/>
          <xsl:if test="$barcode != ''">
            <xsl:text> · </xsl:text>
            <xsl:value-of select="m:ui('barcode')"/>
            <xsl:text> </xsl:text>
            <xsl:value-of select="$barcode"/>
          </xsl:if>
          <xsl:if test="@location">
            <xsl:text> · </xsl:text>
            <xsl:value-of select="@location"/>
          </xsl:if>
        </xsl:for-each>
      </span>
    </xsl:if>
    <xsl:if test="self::car:component and @source-row">
      <span class="origin">
        <xsl:value-of select="m:ui(if ($format = 'yale-custom-csv') then 'row' else 'component')"/>
        <xsl:text> </xsl:text>
        <xsl:value-of select="@source-row"/>
      </span>
    </xsl:if>
  </xsl:template>
  <xsl:template match="text()" mode="m:tree-inline">
    <xsl:value-of select="."/>
  </xsl:template>
  <xsl:template match="car:inline[@render = 'bold']" mode="m:tree-inline">
    <strong>
      <xsl:apply-templates mode="m:tree-inline"/>
    </strong>
  </xsl:template>
  <xsl:template match="car:inline[@render = 'underline']" mode="m:tree-inline">
    <span class="underline">
      <xsl:apply-templates mode="m:tree-inline"/>
    </span>
  </xsl:template>
  <xsl:template match="car:inline" mode="m:tree-inline">
    <em>
      <xsl:apply-templates mode="m:tree-inline"/>
    </em>
  </xsl:template>
</xsl:stylesheet>
