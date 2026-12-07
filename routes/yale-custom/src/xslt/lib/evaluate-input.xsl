<?xml version='1.0' encoding='UTF-8'?>
<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors" xmlns:csv="urn:yale:csv:1" xmlns:car="urn:yale:canonical-archival-record:1" xmlns:m="urn:yale:bulk-import-workflow:local" version="3.0" exclude-result-prefixes="xs err csv car m">
  <xsl:template name="m:evaluate-input" as="element(evaluation)">
    <xsl:param name="source" as="xs:string"/>
    <xsl:param name="operation" as="xs:string" select="'check'"/>
    <xsl:param name="source-kind" as="xs:string" select="''"/>
    <xsl:try>
      <xsl:variable name="csv" select="$source-kind='yale-custom-csv' or ($source-kind='' and matches($source,'\.csv$','i'))"/>
      <xsl:variable name="root" select="if (not($csv)) then m:read-xml($source)/* else ()"/>
      <xsl:variable name="kind" select="if ($csv) then 'yale-custom-csv' else if ($source-kind='canonical') then 'canonical' else m:kind-of-root($root)"/>
      <xsl:choose>
        <xsl:when test="$kind = 'yale-custom-csv'">
          <xsl:call-template name="m:evaluate-csv">
            <xsl:with-param name="source" select="$source"/><xsl:with-param name="operation" select="$operation"/>
          </xsl:call-template>
        </xsl:when>
        <xsl:otherwise>
          <xsl:if test="not(m:is-ead-kind($kind) or $kind = 'canonical')">
            <xsl:sequence select="error(QName('urn:yale:bulk-import-workflow:local', 'unsupported-source'))"/>
          </xsl:if>
          <xsl:variable name="record" as="element(car:record)">
            <xsl:choose>
              <xsl:when test="$kind = 'canonical'">
                <xsl:sequence select="$root[self::car:record]"/>
              </xsl:when>
              <xsl:otherwise>
                <xsl:call-template name="m:ead-to-canonical">
                  <xsl:with-param name="ead-root" select="$root"/>
                </xsl:call-template>
              </xsl:otherwise>
            </xsl:choose>
          </xsl:variable>
          <xsl:variable name="issues" as="element(issue)*">
            <xsl:sequence select="m:canonical-issues($record, ())"/>
            <xsl:if test="m:is-ead-kind($kind) and count($root//*[m:ead-is-component(.)]) != count($record//car:component)">
              <xsl:sequence select="m:issue('ead-components', (), '', (), map{})"/>
            </xsl:if>
          </xsl:variable>
          <evaluation>
            <xsl:call-template name="m:make-report">
              <xsl:with-param name="source" select="$source"/>
              <xsl:with-param name="format" select="$kind"/>
              <xsl:with-param name="issues" select="$issues"/>
              <xsl:with-param name="canonical-checked" select="true()"/>
              <xsl:with-param name="components" select="count($record//car:component)"/>
            </xsl:call-template>
            <xsl:sequence select="$record"/>
          </evaluation>
        </xsl:otherwise>
      </xsl:choose>
      <xsl:catch>
        <xsl:variable name="report" as="element(validation-report)">
          <xsl:call-template name="m:make-report">
            <xsl:with-param name="source" select="$source"/>
            <xsl:with-param name="format" select="'unknown'"/>
            <xsl:with-param name="issues" select="m:failure-issue($err:code)"/>
            <xsl:with-param name="canonical-checked" select="false()"/>
            <xsl:with-param name="entry-checked" select="false()"/>
          </xsl:call-template>
        </xsl:variable>
        <evaluation>
          <validation-report>
            <xsl:copy-of select="$report/@*, $report/node()"/>
            <diagnostic code="{$err:code}">
              <xsl:value-of select="$err:description"/>
            </diagnostic>
          </validation-report>
        </evaluation>
      </xsl:catch>
    </xsl:try>
  </xsl:template>
</xsl:stylesheet>
