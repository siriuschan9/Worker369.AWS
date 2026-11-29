using namespace System.Management.Automation

function Get-SecurityGroupRuleExpression
{
    [Alias('sgr_expr')]
    [CmdletBinding(DefaultParameterSetName = 'RuleId')]
    [OutputType([string])]

    param (
        [Parameter(
            ParameterSetName = 'RuleId',
            Position = 0,
            Mandatory,
            ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('RuleId')]
        [ValidatePattern('sgr-[0-9a-f]{17}')]
        [String]
        $SecurityGroupRuleId,

        [Parameter(ParameterSetName = 'GroupId', Mandatory)]
        [ValidatePattern('sg-[0-9a-f]{17}')]
        [String]
        $GroupId,

        [Parameter(ParameterSetName = 'TagName', Mandatory)]
        [string]
        $TagName,

        [Parameter(ParameterSetName = 'GroupName', Mandatory)]
        [string]
        $GroupName,

        [switch]
        $PlainText
    )

    BEGIN
    {
        # For easy pick up later.
        $_param_set  = $PSCmdlet.ParameterSetName
        $_plain_text = $PlainText.IsPresent
    }

    PROCESS
    {
        # Copy parameter to private variable
        $_rule_id    = $SecurityGroupRuleId
        $_group_id   = $GroupId
        $_group_name = $GroupName
        $_tag_name   = $TagName

        switch ($_param_set)
        {
            'RuleId' {
                $_filter_name  = 'security-group-rule-id'
                $_filter_value = $_rule_id
            }
            'GroupId' {
                $_filter_name  = 'group-id'
                $_filter_value = $_group_id
            }
            'GroupName' {
                $_filter_name  = 'group-name'
                $_filter_value = $_group_name
            }
            'TagName' {
                $_filter_name  = 'tag:Name'
                $_filter_value = $_tag_name
            }
        }

        try {
            # Get-EC2SecurityGroupRule does not support using group-name, and
            # We are using tag:Name filter for the group, not for the rule.
            if ($_param_set -in @('GroupName', 'TagName'))
            {
                $_sg_list = Get-EC2SecurityGroup -Verbose:$false -Filter @{
                    Name   = $_filter_name
                    Values = $_filter_value
                }
                # If no Security Groups matched the filter value, exit early.
                if (-not $_sg_list)
                {
                    Write-Error "No Security Groups were found for '$_filter_value'."
                    return
                }
                # If multiple Security Groups matched the filter value, exit early.
                if ($_sg_list.Count -gt 1)
                {
                    Write-Error (
                        "Multiple Security Groups were found for '$_filter_value'. " +
                        "It must match one Security Group only.")
                    return
                }
                $_sg           = $_sg_list[0]
                $_filter_name  = 'group-id'
                $_filter_value = $_sg.GroupId
            }

            $_rule_list = Get-EC2SecurityGroupRule -Verbose:$false -Filter @{
                Name   = $_filter_name
                Values = $_filter_value
            }
        }
        catch {
            # Remove caught exception emitted into $Error list.
            Pop-ErrorRecord $_

            # Report error as non-terminating.
            $PSCmdlet.WriteError($_)

            # Continue the next item in the pipeline
            return
        }

        $_expr_list = foreach ($_rule in $_rule_list)
        {
            # 1. Direction
            $_direction = $_rule.IsEgress ? 'out' : 'in'

            # 2. Protocol
            $_protocol = $_rule.IpProtocol

            # 3. Port Range
            $_port_range =
            if($_rule.IpProtocol -eq 'icmp' -or $_rule.IpProtocol -eq 'icmpv6') {
                "$($_rule.FromPort),$($_rule.ToPort)"

            } elseif($_rule.FromPort -eq $_rule.ToPort) { # includes -1 {
                "$($_rule.FromPort)"
            }
            else {
                "$($_rule.FromPort)-$($_rule.ToPort)"
            }

            # 4. Remote Address
            $_remote_addr = $_rule.PrefixListId
            $_remote_addr = $_remote_addr ?? $_rule.ReferencedGroupInfo.GroupId
            $_remote_addr = $_remote_addr ?? $_rule.CidrIpv4
            $_remote_addr = $_remote_addr ?? $_rule.CidrIpv6

            # 5. Description
            $_description = $_rule.Description

            if ($_plain_text) {
                "$($_direction);$($_protocol);$($_port_range);$($_remote_addr);$($_description)"
            } else {
                "$($_direction)$($PSSTyle.Dim);$($PSSTyle.Reset)" +
                "$($_protocol)$($PSSTyle.Dim);$($PSSTyle.Reset)" +
                "$($_port_range)$($PSSTyle.Dim);$($PSSTyle.Reset)" +
                "$($_remote_addr)$($PSSTyle.Dim);$($PSSTyle.Reset)" +
                "$($_description)"
            }
        }
        $_expr_list | Sort-Object
    }
}